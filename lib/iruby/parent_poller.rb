module IRuby
  # @private
  class ParentPoller
    def start
      parent_pid = ENV.fetch('JPY_PARENT_PID', 0).to_i
      return unless parent_pid > 1
      return if /mswin|mingw/.match?(RUBY_PLATFORM)

      # An orphan is re-parented to init or to the nearest subreaper (e.g.
      # systemd --user), so watch for any change of the parent. If
      # JPY_PARENT_PID isn't the direct parent, fall back to watching for init.
      parent_pid = nil unless Process.ppid == parent_pid
      @thread = Thread.start do
        IRuby.logger.warn("parent process poller thread started.")
        loop do
          begin
            current_ppid = Process.ppid
            if parent_pid ? current_ppid != parent_pid : current_ppid == 1
              IRuby.logger.warn("parent process appears to exited, shutting down.")
              exit!(1)
            end
            sleep 1
          rescue Errno::EINTR
            # ignored
          end
        end
      end
    end

    def stop
      return unless @thread&.alive?

      @thread.kill
      @thread.join
    end
  end
end
