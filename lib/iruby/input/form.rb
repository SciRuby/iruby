require 'securerandom'

module IRuby
  module Input
    class InputForm < Widget
      needs :fields, buttons: []

      def widget_js
        javascript = <<-JS
          var remove = function () {
            Jupyter.notebook.kernel.send_input_reply(
              JSON.stringify({
                '#{@id = SecureRandom.uuid}': null
              })
            );
          };

          $("#iruby-form").on("remove", remove);

          $('#iruby-form').submit(function(event) {
            // Named controls can shadow methods on the form instance.
            if (!HTMLFormElement.prototype.reportValidity.call(this)) {
              event.stopImmediatePropagation();
              return false;
            }

            var result = Object.create(null);
            $(this).off('remove', remove);

            $('[data-iruby-key]').each(function() {
              var field = $(this);
              var key = field.attr('data-iruby-key');
              var value = field.is('.iruby-field, .iruby-date') ? field.val() : field.data('iruby-value');
              if (key && value) {
                result[key] = value;
              }
            });

            Jupyter.notebook.kernel.send_input_reply(
              JSON.stringify({'#{@id}': result})
            );

            $(this).remove();
            return false;
          });

          $('#iruby-form').keydown(function(event) {
            if (event.keyCode == 13 && !event.shiftKey) {
              $('#iruby-form').submit();
            } else if (event.keyCode == 27) {
              $('#iruby-form').remove();
            }
          });
        JS

        widget_join :widget_js, javascript, *@fields, *@buttons
      end

      def widget_css
        spacing = '#iruby-form > * { margin-bottom: 5px; }'
        widget_join :widget_css, spacing, *@fields, *@buttons
      end

      template <<~'HTML'
        <form class="col-md-12" id="iruby-form"><%= @fields.map(&:to_html).join %></form>
        <%= @buttons.map(&:to_html).join %>
      HTML

      def submit
        session = Kernel.instance.session
        loop do
          reply = session.recv_input
          next unless reply.is_a?(String)

          begin
            result = JSON.parse(reply)
          rescue JSON::ParserError
            next
          end

          next unless result.is_a?(Hash) && result.key?(@id)

          value = result[@id]
          next unless value.nil? || value.is_a?(Hash)

          Display.clear_output
          return value
        end
      end
    end
  end
end
