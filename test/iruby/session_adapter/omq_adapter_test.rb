require_relative 'session_adapter_test_base'
require 'iruby'
require 'socket'
require 'timeout'

module IRubyTest
  if ENV['IRUBY_TEST_SESSION_ADAPTER_NAME'] == 'omq'
    class OmqAdapterTest < SessionAdapterTestBase
      def adapter_class
        IRuby::SessionAdapter::OmqAdapter
      end

      def test_send
        assert(adapter_class.available?)
      end

      def test_recv
        port = free_port
        router, = @session_adapter.make_router_socket('tcp', '127.0.0.1', port)
        dealer = OMQ::DEALER.new(linger: 0)
        dealer.identity = 'client'
        dealer.connect("tcp://127.0.0.1:#{port}")

        dealer << ['<IDS|MSG>', 'request']
        assert_equal(['client', '<IDS|MSG>', 'request'], @session_adapter.recv(router))

        @session_adapter.send(router, ['client', '<IDS|MSG>', 'reply'])
        assert_equal(['<IDS|MSG>', 'reply'], dealer.receive(timeout: 5))
      ensure
        dealer&.close
        @session_adapter.close_socket(router) if router
        @session_adapter.close
      end

      def test_recv_returns_nil_on_timeout
        port = free_port
        router, = @session_adapter.make_router_socket('tcp', '127.0.0.1', port)
        @session_adapter.set_receive_timeout(router, 50)
        assert_nil(Timeout.timeout(5) { @session_adapter.recv(router) })

        dealer = OMQ::DEALER.new(linger: 0)
        dealer.identity = 'client'
        dealer.connect("tcp://127.0.0.1:#{port}")
        dealer << ['<IDS|MSG>', 'request']
        message = Timeout.timeout(5) do
          loop do
            message = @session_adapter.recv(router)
            break message if message
          end
        end
        assert_equal(['client', '<IDS|MSG>', 'request'], message)
      ensure
        dealer&.close
        @session_adapter.close_socket(router) if router
        @session_adapter.close
      end

      def test_heartbeat_loop_echoes_until_shutdown
        port = free_port
        rep, = @session_adapter.make_rep_socket('tcp', '127.0.0.1', port)
        heartbeat = Thread.new { @session_adapter.heartbeat_loop(rep) }
        req = OMQ::REQ.connect("tcp://127.0.0.1:#{port}", linger: 0)

        req << 'ping'
        assert_equal(['ping'], req.receive(timeout: 5))

        @session_adapter.shutdown_heartbeat(rep)
        assert(heartbeat.join(5), 'heartbeat loop kept running after shutdown')
      ensure
        req&.close
        heartbeat&.kill
        @session_adapter.close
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

        messages = 200.times.map { sub.receive(timeout: 5) }
        messages.each do |parts|
          assert_equal([parts.first] * 5, parts)
        end
        assert_equal(200, messages.map(&:first).uniq.size)
      ensure
        sub&.close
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

        messages = drain(sub)
        refute_empty(messages)
        messages.each do |parts|
          assert_equal([parts.first] * 5, parts)
        end
      ensure
        sub&.close
        @session_adapter.close_socket(pub) if pub
        @session_adapter.close
      end

      # A client that stops reading IOPub must not hang kernel shutdown.
      def test_close_with_stalled_subscriber
        port = free_port
        pub, = @session_adapter.make_pub_socket('tcp', '127.0.0.1', port)
        sub = subscriber(port, recv_hwm: 1)
        wait_for_subscription(pub, sub)

        # More than the socket buffers hold, so some output stays queued.
        200.times { @session_adapter.send(pub, ['x' * 100_000]) }

        started = now
        closer = Thread.new do
          @session_adapter.close_socket(pub)
          @session_adapter.close
        end
        assert(closer.join(adapter_class::LINGER + 3), 'close hung with a stalled subscriber')
        assert_operator(now - started, :<, adapter_class::LINGER + 1)
      ensure
        closer&.join
        sub&.close
      end

      private

      def free_port
        server = TCPServer.new('127.0.0.1', 0)
        server.addr[1]
      ensure
        server&.close
      end

      def subscriber(port, recv_hwm: nil)
        sub = OMQ::SUB.new(recv_hwm: recv_hwm, subscribe: '')
        sub.connect("tcp://127.0.0.1:#{port}")
        sub
      end

      # Sends probes until one arrives, then drains the rest.
      def wait_for_subscription(pub, sub)
        subscribed = 50.times.any? do
          @session_adapter.send(pub, ['probe'])
          sub.receive(timeout: 0.1)
        rescue IO::TimeoutError
          false
        end
        flunk('SUB socket received no probes') unless subscribed
        drain(sub)
      end

      def drain(sub)
        messages = []
        loop { messages << sub.receive(timeout: 0.2) }
      rescue IO::TimeoutError
        messages
      end

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end
  end
end
