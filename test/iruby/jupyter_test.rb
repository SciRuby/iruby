require 'iruby/jupyter'

module IRubyTest
  class JupyterDefaultKernelSpecDirectoryTest < TestBase
    sub_test_case("with JUPYTER_DATA_DIR") do
      def test_default
        assert_equal(File.join(ENV["JUPYTER_DATA_DIR"], "kernels"),
                     IRuby::Jupyter.kernelspec_dir)
      end
    end

    sub_test_case("without JUPYTER_DATA_DIR environment variable") do
      def setup
        with_env("JUPYTER_DATA_DIR" => nil) do
          yield
        end
      end

      def test_default_windows_uses_utf8_jupyter_output_without_crlf
        stub(IRuby::Jupyter).windows? { true }
        stub_jupyter_output("C:/ユーザー/Jupyter\r\n")

        with_env('APPDATA' => 'C:/Roaming') do
          assert_equal('C:/ユーザー/Jupyter/kernels', IRuby::Jupyter.kernelspec_dir)
        end
      end

      def test_windows_falls_back_to_appdata_when_jupyter_exits_unsuccessfully
        stub(IRuby::Jupyter).windows? { true }
        stub_jupyter_output("C:/Jupyter\r\n", exit_code: 1)

        with_env('APPDATA' => 'C:/Roaming') do
          assert_equal('C:/Roaming/jupyter/kernels', IRuby::Jupyter.kernelspec_dir)
        end
      end

      def test_windows_falls_back_to_appdata_when_jupyter_output_is_empty
        stub(IRuby::Jupyter).windows? { true }
        stub_jupyter_output('', exit_code: 0)

        with_env('APPDATA' => 'C:/Roaming') do
          assert_equal('C:/Roaming/jupyter/kernels', IRuby::Jupyter.kernelspec_dir)
        end
      end

      def test_windows_falls_back_to_appdata_when_jupyter_is_missing
        stub(IRuby::Jupyter).windows? { true }
        mock(IO).popen.with_any_args { raise Errno::ENOENT }

        with_env('APPDATA' => 'C:/Roaming') do
          assert_equal('C:/Roaming/jupyter/kernels', IRuby::Jupyter.kernelspec_dir)
        end
      end

      def test_default_apple
        apple_only
        assert_equal(File.expand_path('~/Library/Jupyter/kernels'), IRuby::Jupyter.kernelspec_dir)
      end

      def test_default_unix
        unix_only
        with_env('XDG_DATA_HOME' => nil) do
          assert_equal(File.expand_path('~/.local/share/jupyter/kernels'), IRuby::Jupyter.kernelspec_dir)
        end
      end

      private

      def stub_jupyter_output(output, exit_code: 0)
        # Use a real child process so IO.popen sets the exit status.
        popen = IO.method(:popen)
        script = <<~RUBY
          STDOUT.binmode
          STDOUT.write(#{output.dump})
          exit(#{exit_code})
        RUBY

        mock(IO).popen(
          [{ 'PYTHONIOENCODING' => 'utf-8' }, 'jupyter', '--data-dir'],
          'r:UTF-8',
          err: File::NULL
        ) do |command, mode, **options, &read_output|
          popen.call([command.first, RUBY, '-e', script], mode, **options, &read_output)
        end
      end
    end
  end
end
