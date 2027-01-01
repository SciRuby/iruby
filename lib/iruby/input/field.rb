module IRuby
  module Input
    class Field < Label
      needs default: nil, type: 'text', js_class: 'iruby-field'

      builder :input do |key='input', **params|
        params[:key] = unique_key key
        add_field Field.new(**params)
      end

      field_template <<~'HTML'
        <input class="form-control <%= h(@js_class) %>" data-iruby-key="<%= h(@key) %>"
               type="<%= h(@type) %>"<%= attribute(:value, @default) %> />
      HTML
    end
  end
end
