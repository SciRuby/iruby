module IRuby
  module Input
    # extend the label class for the to_label helper
    class Button < Label
      needs color: :blue, js_class: 'iruby-button'

      COLORS = {
        blue: 'primary',
        gray: 'secondary',
        green: 'success',
        aqua: 'info',
        orange: 'warning',
        red: 'danger',
        none: 'link'
      }

      COLORS.default = 'primary'

      builder :button do |key='done', **params|
        params[:key] = unique_key(key)
        add_button Button.new(**params)
      end

      def widget_css
        ".#{@js_class} { margin-left: 5px; }"
      end

      def widget_js
        <<-JS
          $('.iruby-button').click(function(){
            var button = $(this);
            button.data('iruby-value', true);
            $(this.form).submit();
            button.removeData('iruby-value');
          });
        JS
      end

      template <<~'HTML'
        <button class="btn btn-<%= h(self.class::COLORS[@color]) %> pull-right <%= h(@js_class) %>"
                data-iruby-key="<%= h(@key) %>" form="iruby-form" type="button"><%= h(@label || to_label(@key)) %></button>
      HTML
    end
  end
end
