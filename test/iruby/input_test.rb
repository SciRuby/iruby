module IRubyTest
  class InputTest < TestBase
    def test_render_input_with_defaults
      builder = IRuby::Input::Builder.new { input }
      html = builder.fields.first.to_html
      assert_include(html, 'data-iruby-key="input"')
      assert_include(html, 'type="text"')
    end

    def test_escape_widget_values
      builder = IRuby::Input::Builder.new do
        input 'a"b', label: "<Name>", default: '"<&'
        textarea default: "</textarea><%= 2 + 2 %>"
        button label: "Save & close"
      end
      form = IRuby::Input::InputForm.new(fields: builder.fields, buttons: builder.buttons)
      html = form.to_html
      assert_include(html, 'data-iruby-key="a&quot;b"')
      assert_include(html, '&lt;Name&gt;')
      assert_include(html, 'value="&quot;&lt;&amp;"')
      assert_include(html, '&lt;/textarea&gt;&lt;%= 2 + 2 %&gt;')
      assert_include(html, 'Save &amp; close')
    end

    def test_choice_defaults
      builder = IRuby::Input::Builder.new do
        radio :count, 0, 1, default: 0
        checkbox "A", "B", default: true
        select "A", "B"
        multiple "A", "B & C", default: ["B & C"]
      end
      radio, checkbox, select, multiple = builder.fields.map(&:to_html)
      assert_include(radio, 'value="0" checked="true"')
      assert_equal(1, radio.scan(/checked=/).size)
      assert_equal(2, checkbox.scan(/checked=/).size)
      assert_not_include(select, 'data-iruby-value=')
      assert_include(select, '<option></option>')
      assert_not_include(multiple, 'size=')
      assert_include(multiple, '<option selected="true">B &amp; C</option>')
    end

    def test_html_and_text_blocks
      builder = IRuby::Input::Builder.new do
        html do
          h1 "A & B"
          div class: "note" do
            strong "<Title>"
            br
            text "Body"
          end
        end
        text "A < B"
      end
      html, text = builder.fields
      expected = '<h1>A &amp; B</h1><div class="note"><strong>&lt;Title&gt;</strong><br />Body</div>'
      assert_equal(expected, html.to_html)
      assert_equal(expected, html.to_html)
      assert_equal('<label>A &lt; B</label>', text.to_html)
    end

    def test_custom_widget
      widget = Class.new(IRuby::Input::Widget) do
        needs :title, tags: []
        template '<strong><%= h(@title) %></strong><%= h(@tags.join(", ")) %>'
      end
      assert_equal("<strong>&amp;</strong>", widget.new(title: "&").to_html)
      assert_raise(ArgumentError) { widget.new }
      assert_raise(ArgumentError) { widget.new(title: "A", typo: true) }
    end

    def test_widget_and_tag_helpers_in_template
      parent = Class.new(IRuby::Input::Widget) do
        needs :child
        template '<div>before<% widget(@child) %>between<%= em "A & B" %>after</div>'
      end
      child = IRuby::Input::Widget.new { strong "child" }
      instance = parent.new(child: child)
      expected = '<div>before<strong>child</strong>between<em>A &amp; B</em>after</div>'
      assert_equal(expected, instance.to_html)
      assert_equal(expected, instance.to_html)
    end

    def test_tag_helper_in_field_template
      field = IRuby::Input::Builder.new { input }.fields.first
      custom_field = Class.new(field.class) do
        field_template '<p><% strong "field" %></p>'
      end
      html = custom_field.new(label: "Name", icon: "!").to_html
      assert_include(html, '<span class="input-group-addon">Name</span>')
      assert_include(html, '<p><strong>field</strong></p>')
      assert_include(html, '<span class="input-group-addon">!</span>')
    end

    def test_date_default_and_result
      today = Time.local(2024, 2, 29)
      builder = IRuby::Input::Builder.new { date default: today }
      assert_include(builder.fields.first.to_html, 'value="02/29/2024"')
      assert_equal({date: today}, builder.process_result("date" => "02/29/2024"))
      assert_raise_kind_of(ArgumentError) do
        builder.process_result("date" => "02/29/2025")
      end
    end

    def test_date_uses_gregorian_calendar
      builder = IRuby::Input::Builder.new { date }
      assert_equal(Time.local(1582, 10, 4), builder.process_result("date" => "10/04/1582")[:date])
      assert_equal(Time.local(1582, 10, 10), builder.process_result("date" => "10/10/1582")[:date])
      assert_raise_kind_of(ArgumentError) do
        builder.process_result("date" => "02/29/1500")
      end
    end

    def test_unique_keys_across_strings_and_symbols
      builder = IRuby::Input::Builder.new do
        input "name"
        input :name2
        input :name
        button "name"
      end
      form = IRuby::Input::InputForm.new(fields: builder.fields, buttons: builder.buttons)
      assert_equal(%w[name name2 name3 name4], form.to_html.scan(/data-iruby-key="([^"]+)"/).flatten)
    end

    def test_popup_escapes_multiline_strings
      title = "What's next?\nC:\\temp"
      builder = IRuby::Input::Builder.new do
        textarea default: "First\nSecond"
        button label: "Save\\Close"
      end
      form = IRuby::Input::InputForm.new(fields: builder.fields)
      popup = IRuby::Input::Popup.new(title: title, form: form, buttons: builder.buttons)
      script = popup.widget_js
      assert_include(script, JSON.generate(title))
      assert_include(script, JSON.generate(form.to_html))
      assert_include(script, JSON.generate(builder.buttons.first.to_html))
    end

    def test_file_and_submit_button
      builder = IRuby::Input::Builder.new do
        file :upload
        button :save
      end
      # Buttons are rendered outside the form, including in the popup footer.
      assert_include(builder.buttons.first.to_html, 'form="iruby-form"')
      upload = {"name" => "note.txt", "data" => "data:text/plain;base64,SGVsbG8="}
      result = builder.process_result("upload" => upload, "save" => true)
      assert_equal({name: "note.txt", data: "Hello", content_type: "text/plain"}, result[:upload])
      assert_equal(true, result[:save])
    end

    def test_input_waits_for_its_own_reply
      with_session_adapter("test")
      replies = [nil, "invalid", "[]", '{"current":false}']
      replies.concat(Array.new(20_000, '{"previous":null}'))
      replies << '{"current":{"input":"Alice"}}'

      assert_rr do
        stub(SecureRandom).uuid { "current" }
        stub(IRuby::Kernel.instance.session).recv_input do
          flunk("Unexpected input request") if replies.empty?
          replies.shift
        end
        mock(IRuby::Display).clear_output
        assert_equal("Alice", IRuby.input)
      end
    end

    def test_cancel_popup
      with_session_adapter("test")
      assert_rr do
        stub(SecureRandom).uuid { "current" }
        mock(IRuby::Kernel.instance.session).recv_input { '{"current":null}' }
        mock(IRuby::Display).clear_output
        result = IRuby.popup do
          input
          cancel
        end
        assert_nil(result)
      end
    end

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
