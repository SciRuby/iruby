module IRubyTest
  class CommTest < TestBase
    def setup
      super
      @comm_id = SecureRandom.uuid
      @other_id = SecureRandom.uuid
      @target_name = SecureRandom.uuid
      with_session_adapter("test")
      @kernel = IRuby::Kernel.instance
      @messages = []
      @kernel.session.adapter.send_callback = ->(socket, msg) do
        assert_equal(:PUB, socket.type)
        @messages << [msg[:header]["msg_type"], msg[:metadata], msg[:content]]
      end
    end

    def teardown
      IRuby::Comm.comm.delete(@comm_id)
      IRuby::Comm.comm.delete(@other_id)
      IRuby::Comm.target.delete(@target_name)
      super
    end

    def test_kernel_initiated_comm
      comm = IRuby::Comm.new(@target_name, @comm_id)
      comm.open({ "source" => "kernel" }, value: "opened")
      assert_same(comm, IRuby::Comm.comm[@comm_id])
      comm.send(value: "updated")
      comm.close(value: "closed")
      assert_false(IRuby::Comm.comm.key?(@comm_id))

      assert_equal([
        ["comm_open", { "source" => "kernel" },
         { "comm_id" => @comm_id, "target_name" => @target_name, "data" => { "value" => "opened" } }],
        ["comm_msg", {}, { "comm_id" => @comm_id, "data" => { "value" => "updated" } }],
        ["comm_close", {}, { "comm_id" => @comm_id, "data" => { "value" => "closed" } }],
      ], @messages)
    end

    def test_frontend_comm_replies_with_the_received_id
      target = Class.new(IRuby::Comm)
      IRuby::Comm.target[@target_name] = target
      @kernel.comm_open(content: { "comm_id" => @comm_id, "target_name" => @target_name })
      comm = IRuby::Comm.comm.fetch(@comm_id)
      assert_instance_of(target, comm)
      comm.send(value: "reply")

      assert_equal([
        ["comm_msg", {}, { "comm_id" => @comm_id, "data" => { "value" => "reply" } }],
      ], @messages)
    end

    def test_message_and_close_are_routed_by_comm_id
      IRuby::Comm.target[@target_name] = IRuby::Comm
      callbacks = []
      [@comm_id, @other_id].each do |id|
        @kernel.comm_open(content: { "comm_id" => id, "target_name" => @target_name })
        comm = IRuby::Comm.comm.fetch(id)
        comm.on_msg { |data| callbacks << [:message, id, data] }
        comm.on_close do |data|
          assert_same(comm, IRuby::Comm.comm[id])
          callbacks << [:close, id, data]
        end
      end

      @kernel.comm_msg(content: { "comm_id" => @other_id, "data" => { "value" => 1 } })
      @kernel.comm_close(content: { "comm_id" => @other_id, "data" => { "reason" => "done" } })
      @kernel.comm_msg(content: { "comm_id" => @comm_id, "data" => { "value" => 2 } })

      assert_equal([
        [:message, @other_id, { "value" => 1 }],
        [:close, @other_id, { "reason" => "done" }],
        [:message, @comm_id, { "value" => 2 }],
      ], callbacks)
      assert_false(IRuby::Comm.comm.key?(@other_id))
    end
  end
end
