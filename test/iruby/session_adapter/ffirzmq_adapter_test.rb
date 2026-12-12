require_relative 'session_adapter_test_base'
require 'iruby'
require 'socket'
require 'timeout'

module IRubyTest
  if ENV['IRUBY_TEST_SESSION_ADAPTER_NAME'] == 'ffi-rzmq'
    class FfirzmqAdapterTest < SessionAdapterTestBase
      def adapter_class
        IRuby::SessionAdapter::FfirzmqAdapter
      end

      def test_send
        assert(adapter_class.available?)
      end

      def test_recv
        omit
      end

      # Kernel output can be published from any thread, so multipart
      # messages from concurrent senders must not interleave.
      def test_send_from_multiple_threads
        port = free_port
        pub, = @session_adapter.make_pub_socket('tcp', '127.0.0.1', port)
        sub = subscriber(port)
        wait_for_subscription(pub, sub)

        threads = 4.times.map do |t|
          Thread.new do
            50.times do |i|
              tag = "#{t}-#{i}"
              @session_adapter.send(pub, Array.new(5) { tag })
            end
          end
        end
        threads.each(&:join)

        messages = 200.times.map { receive_strings(sub) }
        messages.each do |parts|
          assert_equal([parts.first] * 5, parts)
        end
        assert_equal(200, messages.map(&:first).uniq.size)
      ensure
        sub&.close
        pub&.setsockopt(ZMQ::LINGER, 0)
        @session_adapter.close_socket(pub) if pub
        @session_adapter.close
      end

      # A cell's Timeout can fire while its output is being published. The
      # interrupted message must still go out whole, or its frames merge
      # with the next message.
      def test_send_interrupted_by_timeout
        port = free_port
        pub, = @session_adapter.make_pub_socket('tcp', '127.0.0.1', port)
        sub = subscriber(port)
        wait_for_subscription(pub, sub)

        tag = 0
        100.times do
          Timeout.timeout(0.001) do
            loop do
              tag += 1
              @session_adapter.send(pub, Array.new(5) { tag.to_s })
            end
          end
        rescue Timeout::Error
        end

        sub.setsockopt(ZMQ::RCVTIMEO, 200)
        messages = []
        loop do
          parts = []
          break unless ZMQ::Util.resultcode_ok?(sub.recv_strings(parts))
          messages << parts
        end
        refute_empty(messages)
        messages.each do |parts|
          assert_equal([parts.first] * 5, parts)
        end
      ensure
        sub&.close
        pub&.setsockopt(ZMQ::LINGER, 0)
        @session_adapter.close_socket(pub) if pub
        @session_adapter.close
      end

      # A client that stops reading IOPub must not hang kernel shutdown.
      def test_close_with_stalled_subscriber
        linger = adapter_class::LINGER / 1000.0
        port = free_port
        pub, = @session_adapter.make_pub_socket('tcp', '127.0.0.1', port)

        # The client runs in another process, so it gets its own context:
        # terminating the adapter's context must not wait for it.
        sub_context = ZMQ::Context.new
        sub = sub_context.socket(ZMQ::SUB)
        sub.setsockopt(ZMQ::RCVHWM, 1)
        sub.setsockopt(ZMQ::SUBSCRIBE, '')
        sub.setsockopt(ZMQ::LINGER, 0)
        sub.connect("tcp://127.0.0.1:#{port}")
        wait_for_subscription(pub, sub)

        # More than the socket buffers hold, so some output stays queued.
        200.times { @session_adapter.send(pub, ['x' * 100_000]) }

        started = now
        closer = Thread.new do
          @session_adapter.close_socket(pub)
          @session_adapter.close
        end
        assert(closer.join(linger + 3), 'close hung with a stalled subscriber')
        assert_operator(now - started, :<, linger + 1)
      ensure
        # Closing the client also drops the queued output, which ends a
        # close that hung.
        sub&.close
        if closer
          closer.join
        else
          pub&.setsockopt(ZMQ::LINGER, 0)
          @session_adapter.close_socket(pub) if pub
          @session_adapter.close
        end
        sub_context&.terminate
      end

      private

      def free_port
        server = TCPServer.new('127.0.0.1', 0)
        server.addr[1]
      ensure
        server&.close
      end

      def subscriber(port)
        sub = @session_adapter.__send__(:zmq_context).socket(ZMQ::SUB)
        sub.setsockopt(ZMQ::SUBSCRIBE, '')
        sub.setsockopt(ZMQ::RCVTIMEO, 5000)
        sub.setsockopt(ZMQ::LINGER, 0)
        sub.connect("tcp://127.0.0.1:#{port}")
        sub
      end

      # Sends probes until one arrives, then drains the rest.
      def wait_for_subscription(pub, sub)
        sub.setsockopt(ZMQ::RCVTIMEO, 100)
        subscribed = 50.times.any? do
          @session_adapter.send(pub, ['probe'])
          ZMQ::Util.resultcode_ok?(sub.recv_strings([]))
        end
        flunk('SUB socket received no probes') unless subscribed
        loop { break unless ZMQ::Util.resultcode_ok?(sub.recv_strings([])) }
        sub.setsockopt(ZMQ::RCVTIMEO, 5000)
      end

      def receive_strings(sub)
        parts = []
        rc = sub.recv_strings(parts)
        ZMQ::Util.error_check('zmq_msg_recv', rc)
        parts
      end

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end
  end
end
