module IRuby
  module Input
    class Cancel < Widget
      needs :label

      builder :cancel do |label='Cancel'|
        add_button Cancel.new(label: label)
      end

      def widget_css
        ".iruby-cancel { margin-left: 5px; }"
      end

      def widget_js
        <<-JS
          $('.iruby-cancel').click(function(){
            $('#iruby-form').remove();
          });
        JS
      end

      template <<~'HTML'
        <button class="btn btn-danger pull-right iruby-cancel"
                data-dismiss="modal" type="button"><%= h(@label) %></button>
      HTML
    end
  end
end
