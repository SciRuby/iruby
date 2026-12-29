module IRuby
  module Jupyter
    class << self
      # User's default kernelspec directory is described here:
      #     https://docs.jupyter.org/en/latest/use/jupyter-directories.html
      def default_data_dir
        data_dir = ENV["JUPYTER_DATA_DIR"]
        return data_dir if data_dir

        case
        when windows?
          data_dir = jupyter_data_dir
          return data_dir if data_dir

          appdata = ENV.fetch('APPDATA', '')
          if !appdata.empty?
            File.join(appdata, 'jupyter')
          else
            jupyter_config_dir = ENV.fetch('JUPYTER_CONFIG_DIR', File.expand_path('~/.jupyter'))
            File.join(jupyter_config_dir, 'data')
          end
        when apple?
          File.expand_path('~/Library/Jupyter')
        else
          xdg_data_home = ENV.fetch('XDG_DATA_HOME', '')
          data_home = xdg_data_home[0] ? xdg_data_home : File.expand_path('~/.local/share')
          File.join(data_home, 'jupyter')
        end
      end

      def kernelspec_dir(data_dir=nil)
        data_dir ||= default_data_dir
        File.join(data_dir, 'kernels')
      end

      private

      def jupyter_data_dir
        env = { 'PYTHONIOENCODING' => 'utf-8' }
        data_dir = IO.popen([env, 'jupyter', '--data-dir'], 'r:UTF-8', err: File::NULL, &:read).chomp
        data_dir if $?.success? && !data_dir.empty?
      rescue Errno::ENOENT
        nil
      end

      def windows?
        /mingw|mswin/ =~ RUBY_PLATFORM
      end

      def apple?
        /darwin/ =~ RUBY_PLATFORM
      end
    end
  end
end
