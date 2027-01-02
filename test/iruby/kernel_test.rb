require "timeout"

module IRubyTest
  class KernelTest < TestBase
    def setup
      super
      with_session_adapter("test")
      @kernel = IRuby::Kernel.instance
    end

    sub_test_case("iruby_initialized event") do
      def setup
        super
        @initialized_kernel = nil
        @callback = IRuby::Kernel.events.register(:initialized) do |kernel|
          @initialized_kernel = kernel
        end
      end

      def teardown
        IRuby::Kernel.events.unregister(:initialized, @callback)
        super
      end

      def test_iruby_initialized_event
        with_session_adapter("test")
        assert_same(IRuby::Kernel.instance, @initialized_kernel)
      end
    end

    def test_starts_and_stops_parent_poller
      poller = IRuby::ParentPoller.new
      calls = []

      assert_rr do
        stub(IRuby::ParentPoller).new { poller }
        stub(poller).start { calls << :start }
        stub(poller).stop { calls << :stop }

        with_session_adapter("test")
        assert_equal([:start], calls)

        IRuby::Kernel.instance.close
        assert_equal([:start, :stop], calls)
      end
    end

    def test_execute_request
      obj = Object.new

      class << obj
        def to_html
          "<b>HTML</b>"
        end

        def inspect
          "!!! inspect !!!"
        end
      end

      ::IRubyTest.define_singleton_method(:test_object) { obj }

      msg_types = []
      execute_reply = nil
      execute_result = nil
      @kernel.session.adapter.send_callback = ->(sock, msg) do
        header = msg[:header]
        content = msg[:content]
        msg_types << header["msg_type"]
        case header["msg_type"]
        when "execute_reply"
          execute_reply = content
        when "execute_result"
          execute_result = content
        end
      end

      msg = {
        content: {
          "code" => "IRubyTest.test_object",
          "silent" => false,
          "store_history" => false,
          "user_expressions" => {},
          "allow_stdin" => false,
          "stop_on_error" => true,
        }
      }
      @kernel.execute_request(msg)

      assert_equal({
                     msg_types: [ "execute_input", "execute_result", "execute_reply" ],
                     execute_reply: {
                       status: "ok",
                       user_expressions: {},
                     },
                     execute_result: {
                       data: {
                         "text/html" => "<b>HTML</b>",
                         "text/plain" => "!!! inspect !!!"
                       },
                       metadata: {},
                     }
                   },
                   {
                     msg_types: msg_types,
                     execute_reply: {
                       status: execute_reply["status"],
                       user_expressions: execute_reply["user_expressions"]
                     },
                     execute_result: {
                       data: execute_result["data"],
                       metadata: execute_result["metadata"]
                     }
                   })
    end

    def test_complete_request_uses_codepoint_offsets
      replies = []
      @kernel.session.adapter.send_callback = ->(_socket, msg) { replies << msg }

      @kernel.complete_request(content: {
        "code" => "\"😀\"\nreq_more\nlater",
        "cursor_pos" => 7,
      })

      assert_equal(1, replies.size)
      reply = replies.first
      assert_equal("complete_reply", reply[:header]["msg_type"])
      assert_equal([4, 7], reply[:content].values_at("cursor_start", "cursor_end"))
      assert_include(reply[:content]["matches"], "require")
    end

    def test_complete_request_defaults_to_end_of_code
      reply = nil
      @kernel.session.adapter.send_callback = ->(_socket, msg) { reply = msg }

      @kernel.complete_request(content: { "code" => "\"😀\"\nreq" })

      assert_equal("complete_reply", reply[:header]["msg_type"])
      assert_equal([4, 7], reply[:content].values_at("cursor_start", "cursor_end"))
      assert_include(reply[:content]["matches"], "require")
    end

    def test_complete_request
      # The cursor is right after "String.ins" in each cell.
      [
        ["x = String.ins", 4, 14],
        ["x = String.ins\nputs x", 4, 14],
        ["# 日本語 😀\nString.ins\nputs 1", 8, 18],
      ].each do |code, cursor_start, cursor_pos|
        reply = nil
        @kernel.session.adapter.send_callback = ->(sock, msg) { reply = msg[:content] }

        @kernel.complete_request(content: { "code" => code, "cursor_pos" => cursor_pos })

        assert_equal([cursor_start, cursor_pos], reply.values_at("cursor_start", "cursor_end"), code)
        assert_include(reply["matches"], "String.inspect", code)
      end
    end

    # Jupyter clients send shutdown_request on the control channel, while
    # the shell loop waits for its next request.
    def test_shutdown_request_on_control_channel
      adapter = @kernel.session.adapter
      control_port = @kernel.session.config['control_port']
      request = adapter.__send__(:serialize, ['client'],
                                 { msg_type: 'shutdown_request', msg_id: 'shutdown-1' },
                                 {}, { restart: false })
      control = Queue.new
      shell_waiting = Queue.new

      replies = []
      adapter.send_callback = ->(sock, msg) do
        replies << msg if sock.port == control_port
      end

      assert_rr do
        stub(adapter).recv do |sock|
          sleep 0.01
          if sock.port == control_port
            control.pop unless control.empty?
          else
            shell_waiting << true if shell_waiting.empty?
            nil
          end
        end

        runner = Thread.new { @kernel.run }
        Timeout.timeout(5) { shell_waiting.pop }
        control << request
        assert(runner.join(5), 'Kernel#run kept waiting for shell requests')
      ensure
        runner&.kill
      end

      assert_equal(1, replies.size)
      reply = replies.first
      assert_equal([['client'], 'shutdown_reply', 'shutdown-1', { 'status' => 'ok', 'restart' => false }],
                   [reply[:idents], reply[:header]['msg_type'],
                    reply[:parent_header]['msg_id'], reply[:content]])
    end

    def test_events_around_of_execute_request
      event_history = []

      @kernel.events.register(:pre_execute) do
        event_history << :pre_execute
      end

      @kernel.events.register(:pre_run_cell) do |exec_info|
        event_history << [:pre_run_cell, exec_info]
      end

      @kernel.events.register(:post_execute) do
        event_history << :post_execute
      end

      @kernel.events.register(:post_run_cell) do |result|
        event_history << [:post_run_cell, result]
      end

      msg = {
        content: {
          "code" => "true",
          "silent" => false,
          "store_history" => false,
          "user_expressions" => {},
          "allow_stdin" => false,
          "stop_on_error" => true,
        }
      }
      @kernel.execute_request(msg)

      msg = {
        content: {
          "code" => "true",
          "silent" => true,
          "store_history" => false,
          "user_expressions" => {},
          "allow_stdin" => false,
          "stop_on_error" => true,
        }
      }
      @kernel.execute_request(msg)

      assert_equal([
                     :pre_execute,
                     [:pre_run_cell, IRuby::ExecutionInfo.new("true", false, false)],
                     :post_execute,
                     [:post_run_cell, true],
                     :pre_execute,
                     :post_execute
                   ],
                   event_history)
    end

    sub_test_case("#switch_backend!") do
      sub_test_case("") do
        def test_switch_backend
          classes = []

          # First pick the default backend class
          classes << @kernel.instance_variable_get(:@backend).class

          @kernel.switch_backend!(:pry)
          classes << @kernel.instance_variable_get(:@backend).class

          @kernel.switch_backend!(:irb)
          classes << @kernel.instance_variable_get(:@backend).class

          @kernel.switch_backend!(:pry)
          classes << @kernel.instance_variable_get(:@backend).class

          @kernel.switch_backend!(:plain)
          classes << @kernel.instance_variable_get(:@backend).class

          assert_equal([
                         IRuby::PlainBackend,
                         IRuby::PryBackend,
                         IRuby::PlainBackend,
                         IRuby::PryBackend,
                         IRuby::PlainBackend
                       ],
                       classes)
        end
      end
    end
  end
end
