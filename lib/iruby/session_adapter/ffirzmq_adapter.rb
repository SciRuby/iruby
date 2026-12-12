module IRuby
  module SessionAdapter
    class FfirzmqAdapter < BaseAdapter
      # Bounds how long closing a socket waits to flush pending replies and
      # output, in milliseconds. libzmq waits forever by default, so a client
      # that stops reading IOPub would hang shutdown in zmq_ctx_term.
      LINGER = 1000

      def self.load_requirements
        require 'ffi-rzmq'
      end

      def initialize(config)
        super
        @send_mutex = Mutex.new
      end

      # libzmq sockets are not thread-safe, but output can be published
      # from any thread. Serialize sends so multipart frames don't interleave.
      # Defer Thread#raise (e.g. from Timeout) until the last frame is sent,
      # so an interrupted sender never leaves a message half sent.
      def send(sock, data)
        @send_mutex.synchronize do
          Thread.handle_interrupt(Object => :never) do
            data.each_with_index do |part, i|
              sock.send_string(part, i == data.size - 1 ? 0 : ZMQ::SNDMORE)
            end
          end
        end
      end

      def set_receive_timeout(sock, milliseconds)
        rc = sock.setsockopt(ZMQ::RCVTIMEO, milliseconds)
        ZMQ::Util.error_check('zmq_setsockopt', rc)
      end

      def recv(sock)
        msg = []
        while msg.empty? || sock.more_parts?
          frame = ''
          rc = sock.recv_string(frame)
          if rc == -1
            errno = ZMQ::Util.errno
            next if zmq_errno?(:EINTR, errno)
            return if msg.empty? && zmq_errno?(:EAGAIN, errno)

            ZMQ::Util.error_check('zmq_msg_recv', rc)
          end
          msg << frame
        end
        msg
      end

      def heartbeat_loop(sock)
        # Avoid ZMQ::Device in #357; call libzmq's proxy directly.
        rc = LibZMQ.zmq_proxy(sock.socket, sock.socket, nil)
        errno = ZMQ::Util.errno
        return if rc == -1 && (zmq_errno?(:ETERM, errno) || zmq_errno?(:EINTR, errno))

        ZMQ::Util.error_check('zmq_proxy', rc)
      end

      def shutdown_heartbeat(sock)
        if @zmq_context&.context && LibZMQ.respond_to?(:zmq_ctx_shutdown)
          LibZMQ.zmq_ctx_shutdown(@zmq_context.context)
        end
        close_socket(sock)
      end

      def close
        @zmq_context&.terminate
        @zmq_context = nil
      end

      private

      def make_socket(type_symbol, protocol, host, port)
        case type_symbol
        when :ROUTER, :PUB, :REP
          type = ZMQ.const_get(type_symbol)
        else
          if ZMQ.const_defined?(type_symbol)
            raise ArgumentError, "Unsupported ZMQ socket type: #{type_symbol}"
          else
            raise ArgumentError, "Invalid ZMQ socket type: #{type_symbol}"
          end
        end
        zmq_context.socket(type).tap do |sock|
          sock.setsockopt(ZMQ::LINGER, type_symbol == :REP ? 0 : LINGER)
          sock.bind("#{protocol}://#{host}:#{port}")
        end
      end

      def zmq_context
        @zmq_context ||= ZMQ::Context.new
      end

      def zmq_errno?(name, errno)
        ZMQ.const_defined?(name) && ZMQ.const_get(name) == errno
      end
    end
  end
end
