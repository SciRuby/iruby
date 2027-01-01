module IRuby
  module Input
    class Select < Label
      needs :options, :default

      builder :select do |*args, **params|
        key = :select
        key, *args = args if args.first.is_a? Symbol

        params[:key] = unique_key(key)
        params[:options] = args
        params[:default] ||= false

        unless params[:options].include? params[:default]
          params[:options] = [nil, *params[:options].compact]
        end

        add_field Select.new(**params)
      end

      def widget_css
        <<-CSS
          .iruby-select {
            min-width: 25%;
            margin-left: 0 !important;
          }
        CSS
      end

      def widget_js
        <<-JS
          $('.iruby-select').change(function(){
            $(this).data('iruby-value',
              $(this).find('option:selected').text()
            );
          });
        JS
      end

      field_template <<~'HTML'
        <div class="form-control">
          <select class="iruby-select" data-iruby-key="<%= h(@key) %>"<%= attribute('data-iruby-value', @default) %>>
            <% @options.each do |option| %>
              <option<%= attribute(:selected, @default == option) %>><%= h(option) %></option>
            <% end %>
          </select>
        </div>
      HTML
    end
  end
end
