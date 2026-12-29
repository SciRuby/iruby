module IRubyTest
  class InputTest < TestBase
    def test_decode_binary_file
      type, data = IRuby::Input.decode_file_data("data:image/png;base64,AP+A")
      assert_equal("image/png", type)
      assert_equal([0, 255, 128], data.bytes)
    end

    def test_invalid_file_data
      assert_raise(URI::InvalidURIError) do
        IRuby::Input.decode_file_data("data:text/plain;bas64,SGVsbG8=")
      end
      assert_raise(ArgumentError) do
        IRuby::Input.decode_file_data("data:text/plain;base64,???")
      end
    end
  end
end
