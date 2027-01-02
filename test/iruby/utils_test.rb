module IRubyTest
  class UtilsTest < TestBase
    def test_display_update_publishes_with_the_same_id
      with_session_adapter("test")
      messages = []
      IRuby::Kernel.instance.session.adapter.send_callback = ->(socket, msg) do
        messages << [socket.type, msg[:header]["msg_type"], msg[:content].dig("transient", "display_id")]
      end

      IRuby.display("before", display_id: "progress")
      IRuby.update_display("after", display_id: "progress")

      assert_equal([
        [:PUB, "display_data", "progress"],
        [:PUB, "update_display_data", "progress"],
      ], messages)
    end

    def test_display_prefers_keyword_mime_over_positional_mime
      with_session_adapter("test")
      html = "<b>Hello</b>"
      message = nil
      IRuby::Kernel.instance.session.adapter.send_callback = ->(_socket, msg) { message = msg }

      IRuby.display(html, { mime: "text/plain" }, mime: "text/html")
      assert_equal(html, message&.dig(:content, "data", "text/html"))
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

      sub_test_case("with an empty Hash") do
        def test_table
          assert_equal("<table></table>", IRuby.table({}).object)
        end
      end
    end
  end
end
