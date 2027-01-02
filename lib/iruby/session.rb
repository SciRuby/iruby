require 'iruby/session_adapter'
require 'iruby/session_serializer'
require 'iruby/version'

require 'securerandom'
require 'time'

module IRuby
  class Session
    include SessionSerialize

    # Let the shell and control loops observe a shutdown request while idle.
    SHUTDOWN_POLL_MS = 100

    def initialize(config, adapter_name=nil)
      @config = config
      @adapter = create_session_adapter(config, adapter_name)
      @last_recvd_msg = nil

      setup
      setup_sockets
      setup_heartbeat
      setup_security
    end

    attr_reader :adapter, :config

    def description
      "#{@adapter.name} session adapter"
    end

    def close
      return if @closed

      @closed = true
      begin
        @adapter.shutdown_heartbeat(@hb_socket) if @hb_socket
      ensure
        begin
          stop_heartbeat
        ensure
          begin
            close_sockets
          ensure
            @adapter.close
          end
        end
      end
    end

    # Optional setup hook.
    def setup
    end

    def setup_sockets
      protocol, host = config.values_at('transport', 'ip')
      shell_port = config['shell_port']
      iopub_port = config['iopub_port']
      stdin_port = config['stdin_port']
      control_port = config['control_port']

      @shell_socket, @shell_port = @adapter.make_router_socket(protocol, host, shell_port)
      @iopub_socket, @iopub_port = @adapter.make_pub_socket(protocol, host, iopub_port)
      @stdin_socket, @stdin_port = @adapter.make_router_socket(protocol, host, stdin_port)
      @sockets = {
        publish: @iopub_socket,
        reply:   @shell_socket,
        stdin:   @stdin_socket
      }

      return unless control_port

      @control_socket, @control_port = @adapter.make_router_socket(protocol, host, control_port)
      @sockets[:control] = @control_socket
      @adapter.set_receive_timeout(@shell_socket, SHUTDOWN_POLL_MS)
      @adapter.set_receive_timeout(@control_socket, SHUTDOWN_POLL_MS)
    end

    def setup_heartbeat
      protocol, host = config.values_at('transport', 'ip')
      hb_port = config['hb_port']
      @hb_socket, @hb_port = @adapter.make_rep_socket(protocol, host, hb_port)
      @heartbeat_thread = Thread.start do
        begin
          # Adapters should return when cleanup closes the heartbeat socket/context.
          @adapter.heartbeat_loop(@hb_socket)
        rescue Exception => e
          IRuby.logger.fatal "Kernel heartbeat died: #{e.message}\n#{e.backtrace.join("\n")}" unless @closed
        end
      end
    end

    def setup_security
      @session_id = SecureRandom.uuid
      unless config['key'].empty? || config['signature_scheme'].empty?
        unless config['signature_scheme'] =~ /\Ahmac-/
          raise "Unknown signature_scheme: #{config['signature_scheme']}"
        end
        digest_algorithm = config['signature_scheme'][/\Ahmac-(.*)\Z/, 1]
        @hmac = OpenSSL::HMAC.new(config['key'], OpenSSL::Digest.new(digest_algorithm))
      end
    end

    def send(socket_type, message_type, metadata = nil, content)
      sock = check_socket_type(socket_type)
      idents = if socket_type == :reply && @last_recvd_msg
                 @last_recvd_msg[:idents]
               else
                 message_type == :stream ? "stream.#{content[:name]}" : message_type
               end
      @adapter.send(sock, serialize(idents, make_header(message_type), metadata, content))
    end

    def control?
      !!@control_socket
    end

    # Control requests have their own parent and routing identity.
    def recv_control
      data = @adapter.recv(@control_socket)
      return unless data

      begin
        message = unserialize(data)
        raise ArgumentError, 'header must be a JSON object' unless message[:header].is_a?(Hash)

        message
      rescue StandardError => e
        IRuby.logger.error "Invalid control message: #{e.message}"
        nil
      end
    end

    def send_control(request, message_type, content)
      frames = serialize_frames(request[:idents], make_header(message_type),
                                request[:header], nil, content)
      @adapter.send(@control_socket, frames)
    end

    def recv(socket_type)
      sock = check_socket_type(socket_type)
      data = @adapter.recv(sock)
      return if data.nil? && control? && socket_type == :reply

      @last_recvd_msg = unserialize(data)
    end

    def recv_input
      sock = check_socket_type(:stdin)
      data = @adapter.recv(sock)
      unserialize(data)[:content]["value"]
    end

    private

    def close_sockets
      @sockets&.values&.each do |socket|
        @adapter.close_socket(socket)
      end
    end

    def stop_heartbeat
      return unless @heartbeat_thread&.alive?

      @heartbeat_thread.join(1)
      return unless @heartbeat_thread.alive?

      @heartbeat_thread.kill
      @heartbeat_thread.join
    end

    def make_header(message_type)
      {
        msg_type: message_type,
        msg_id:   SecureRandom.uuid,
        date:     Time.now.utc.iso8601,
        username: 'kernel',
        session:  @session_id,
        version:  IRuby::PROTOCOL_VERSION
      }
    end

    def check_socket_type(socket_type)
      case socket_type
      when :publish, :reply, :stdin
        @sockets[socket_type]
      else
        raise ArgumentError, "Invalid socket type #{socket_type}"
      end
    end

    def create_session_adapter(config, adapter_name)
      adapter_class = SessionAdapter.select_adapter_class(adapter_name)
      adapter_class.new(config)
    end
  end
end
