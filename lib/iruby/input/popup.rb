module IRuby
  module Input
    class Popup < Widget
      needs :title, :form, buttons: []

      def widget_css
        style = '.modal-body { overflow: auto; }'
        widget_join :widget_css, style, @form, *@buttons
      end

      def widget_js
        <<-JS
          require(['base/js/dialog'], function(dialog) {
            var popup = dialog.modal({
              title: #{JSON.generate(@title.to_s)},
              body: #{JSON.generate(@form.to_html)},
              destroy: true,
              sanitize: false,
              keyboard_manager: Jupyter.notebook.keyboard_manager,
              open: function() {
                #{widget_join :widget_js, @form, *@buttons}

                var popup = $(this);

                $('#iruby-form').submit(function() {
                  popup.modal('hide');
                });

                Jupyter.notebook.keyboard_manager.disable();
              }
            });

            popup.find('.modal-footer').each(function(e) {
              $(this).append(#{JSON.generate(@buttons.map(&:to_html).join)});
            });
          });
        JS
      end
    end
  end
end
