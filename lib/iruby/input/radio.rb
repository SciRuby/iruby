module IRuby
  module Input
    class Radio < Label
      needs :options, :default

      builder :radio do |*args, **params|
        key = :radio
        key, *args = args if args.first.is_a? Symbol

        params[:key] = unique_key(key)
        params[:options] = args
        params[:default] ||= false
        add_field Radio.new(**params)
      end

      def widget_css
        <<-CSS
          .iruby-radio.form-control { display: inline-table; }
          .iruby-radio .radio-inline { margin: 0 15px 0 0; }
        CSS
      end

      def widget_js
        <<-JS
          $('.iruby-radio input').change(function(){
            var parent = $(this).closest('.iruby-radio');
            $(parent).data('iruby-value',
              $(parent).find(':checked').val()
            );
          });
          $('.iruby-radio input').trigger('change');
        JS
      end

      field_template <<~'HTML'
        <div class="iruby-radio form-control" data-iruby-key="<%= h(@key) %>"<%= attribute('data-iruby-value', @options.first) %>>
          <% @options.each do |option| %>
            <label class="radio-inline"><input type="radio" name="<%= h(@key) %>"
              <%= attribute(:value, option) %><%= attribute(:checked, @default == option) %> /><%= h(option) %></label>
          <% end %>
        </div>
      HTML
    end
  end
end
