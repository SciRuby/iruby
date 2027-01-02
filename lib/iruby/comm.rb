module IRuby
  # Comm is a new messaging system for bidirectional communication.
  # Both kernel and front-end listens for messages.
  class Comm
    attr_reader :target_name
    attr_writer :on_msg, :on_close

    class << self
      def target; @target ||= {} end
      def comm;   @comm   ||= {} end

      # @private
      def info(target_name)
        comm.to_a.each_with_object({}) do |(comm_id, entry), result|
          name = entry.target_name.to_s
          next unless target_name.nil? || target_name == name

          result[comm_id] = { target_name: name }
        end
      end

      # @private
      def handle_open(content)
        comm_id = content['comm_id']
        target_name = content['target_name']
        comm[comm_id] = target[target_name].new(target_name, comm_id)
      end

      # @private
      def handle_msg(content)
        comm[content['comm_id']].handle_msg(content['data'])
      end

      # @private
      def handle_close(content)
        comm_id = content['comm_id']
        comm[comm_id].handle_close(content['data'])
        comm.delete(comm_id)
      end
    end

    def initialize(target_name, comm_id = SecureRandom.uuid)
      @target_name, @comm_id = target_name, comm_id
    end

    def open(metadata = nil, **data)
      Kernel.instance.session.send(:publish, :comm_open, metadata, comm_id: @comm_id, data: data, target_name: @target_name)
      Comm.comm[@comm_id] = self
    end

    def send(metadata = nil, **data)
      Kernel.instance.session.send(:publish, :comm_msg, metadata, comm_id: @comm_id, data: data)
    end

    def close(metadata = nil, **data)
      Kernel.instance.session.send(:publish, :comm_close, metadata, comm_id: @comm_id, data: data)
      Comm.comm.delete(@comm_id)
    end

    def on_msg(&b)
      @on_msg = b
    end

    def on_close(&b)
      @on_close = b
    end

    def handle_msg(data)
      @on_msg.call(data) if @on_msg
    end

    def handle_close(data)
      @on_close.call(data) if @on_close
    end
  end
end
