module IRuby
  module Input
    class Label < Widget
      needs label: nil, icon: nil

      def self.field_template(source)
        ERB.new(source.chomp).def_method(self, 'field_html')
      end

      template <<~'HTML'
        <div class="iruby-label input-group">
          <span class="input-group-addon"><%= h(@label || to_label(@key)) %></span>
          <%= field_html %>
          <% if @icon %><span class="input-group-addon"><%= h(@icon) %></span><% end %>
        </div>
      HTML

      private

      def to_label label
        label.to_s.tr('_',' ').capitalize
      end
    end
  end
end
