module IRuby
  module Input
    class Textarea < Field
      needs rows: 5

      builder :textarea do |key='textarea', **params|
        params[:key] = unique_key key
        add_field Textarea.new(**params)
      end

      field_template <<~'HTML'
        <textarea class="form-control iruby-field" data-iruby-key="<%= h(@key) %>"<%= attribute(:rows, @rows) %>><%= h(@default) %></textarea>
      HTML
    end
  end
end
