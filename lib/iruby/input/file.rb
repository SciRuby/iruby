module IRuby
  module Input
    class File < Label
      builder :file do |key='file', **params|
        key = unique_key key
        add_field File.new(key: key, **params)

        # tell the builder to process files differently
        process key do |result,key,value|
          content_type, data = Input.decode_file_data(value['data'])

          # get rid of Chrome's silly path
          name = value['name'].sub('C:\\fakepath\\','')

          result[key.to_sym] = {
            name: name,
            data: data,
            content_type: content_type
          }
        end
      end

      def widget_js
        <<-JS
          $('.iruby-file').change(function() {
            var input = $(this);

            $.grep($(this).prop('files'), function(file) {
              var reader = new FileReader();

              reader.addEventListener("load", function(event) {
                input.data('iruby-value', {
                  name: input.val(),
                  data: event.target.result
                });
              });

              reader.readAsDataURL(file);
            });
          });
        JS
      end

      def widget_html
        widget_label do
          input(
            type: 'file',
            :'data-iruby-key' => @key,
            class: 'form-control iruby-file'
          )
        end
      end
    end
  end
end
