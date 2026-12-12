module IRuby
  module SessionAdapter
    # Pure Ruby ZeroMQ through the omq gem (Ruby 3.3+). Needs no libzmq.
    class OmqAdapter < BaseAdapter
      # Bounds how long a closed socket keeps sending pending replies and
      # output, in seconds.
      LINGER = 1

      def self.load_requirements
        require 'omq'
      end

      # OMQ sockets are thread-safe and queue each message whole, so
      # output from several threads never interleaves.
      def send(sock, data)
        sock << data
      end

      def set_receive_timeout(sock, milliseconds)
        sock.recv_timeout = milliseconds / 1000.0
      end

      # Returns nil on a receive timeout, and once the socket is closed.
      def recv(sock)
        sock.receive
      rescue IO::TimeoutError
        nil
      end

      # Returns once the socket is closed: #receive then returns nil.
      def heartbeat_loop(sock)
        while (message = sock.receive)
          sock << message
        end
      end

      private

      def socket_class(type_symbol)
        case type_symbol
        when :ROUTER, :PUB, :REP
          OMQ.const_get(type_symbol)
        else
          if OMQ.const_defined?(type_symbol)
            raise ArgumentError, "Unsupported ZMQ socket type: #{type_symbol}"
          else
            raise ArgumentError, "Invalid ZMQ socket type: #{type_symbol}"
          end
        end
      end

      def make_socket(type_symbol, protocol, host, port)
        linger = type_symbol == :REP ? 0 : LINGER
        socket_class(type_symbol).new(linger: linger).tap do |sock|
          sock.bind("#{protocol}://#{host}:#{port}")
        end
      end
    end
  end
end
