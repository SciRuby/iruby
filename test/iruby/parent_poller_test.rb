require "timeout"

module IRubyTest
  class ParentPollerTest < TestBase
    def setup
      super
      omit('parent polling is disabled on Windows') if windows?
    end

    data('direct parent', [4242, 4242, 1234])
    data('wrapper launch', [999, 1234, 1])
    def test_exits_when_parent_is_lost(ppids)
      ppids = ppids.dup
      poller = IRuby::ParentPoller.new

      with_env("JPY_PARENT_PID" => "4242") do
        assert_rr do
          stub(Process).ppid { ppids.shift || flunk('unexpected PPID read') }
          stub(poller).sleep(1)
          mock(poller).exit!(1) { Thread.exit }

          thread = poller.start
          assert(thread.join(5), 'parent poller did not exit')
          assert_empty(ppids)
        ensure
          thread&.kill
          thread&.join
        end
      end
    end

    def test_stop_joins_the_poller
      poller = IRuby::ParentPoller.new
      waiting = Queue.new
      blocked = Queue.new

      with_env("JPY_PARENT_PID" => "4242") do
        assert_rr do
          stub(Process).ppid { 4242 }
          stub(poller).sleep(1) do
            waiting << true
            blocked.pop
          end

          thread = poller.start
          Timeout.timeout(5) { waiting.pop }
          Timeout.timeout(5) { poller.stop }
          assert_false(thread.alive?)
        ensure
          thread&.kill
          thread&.join
        end
      end
    end
  end
end
