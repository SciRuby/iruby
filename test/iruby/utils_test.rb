module IRubyTest
  class UtilsTest < TestBase
    sub_test_case("display messages") do
      def setup
        super
        with_session_adapter("test")
        @messages = []
        IRuby::Kernel.instance.session.adapter.send_callback = ->(socket, msg) do
          @messages << [socket.type, msg[:header]["msg_type"], msg[:content]]
        end
      end

      def test_display_without_id
        assert_nil(IRuby.display(false, "text"))
        assert_equal([[:PUB, "display_data", {
          "data" => { "text/plain" => "false" },
          "metadata" => {},
        }]], @messages)
      end

      def test_display_with_id_and_update
        assert_nil(IRuby.display("before", "html", mime: "text/html", display_id: "progress"))
        assert_nil(IRuby.update_display("after", { mime: "text/html" }, display_id: "progress"))
        assert_equal([
          [:PUB, "display_data", {
            "data" => { "text/plain" => '"before"', "text/html" => "before" },
            "metadata" => {},
            "transient" => { "display_id" => "progress" },
          }],
          [:PUB, "update_display_data", {
            "data" => { "text/plain" => '"after"', "text/html" => "after" },
            "metadata" => {},
            "transient" => { "display_id" => "progress" },
          }],
        ], @messages)
      end

      def test_nil_does_not_publish
        assert_nil(IRuby.display(nil))
        assert_nil(IRuby.update_display(nil, display_id: "progress"))
        assert_equal([], @messages)
      end

      def test_update_requires_a_valid_display_id
        assert_raise(ArgumentError) { IRuby.update_display("after") }
        assert_raise(ArgumentError) { IRuby.update_display("after", display_id: nil) }
        assert_raise(ArgumentError) { IRuby.display("before", display_id: "") }
        assert_equal([], @messages)
      end
    end

    sub_test_case("IRuby.table") do
      def setup
        @data = {
          X: [ 1, 2, 3 ],
          Y: [ 4, 5, 6 ]
        }
      end
      sub_test_case("without header: option") do
        def test_table
          result = IRuby.table(@data)
          assert_include(result.object, "<th>X</th>")
        end
      end

      sub_test_case("with header: false") do
        def test_table
          result = IRuby.table(@data, header: false)
          assert_not_include(result.object, "<th>X</th>")
        end
      end
    end
  end
end
