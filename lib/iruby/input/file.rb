module IRuby
  module Input
    class File < Label
      builder :file do |key='file', **params|
        key = unique_key key
        add_field File.new(key: key, **params)

        # tell the builder to process files differently
        process key do |result,key,value|
          content_type, data = Input.decode_file_data(value['data'])

          result[key.to_sym] = {
            name: value['name'],
            data: data,
            content_type: content_type
          }
        end
      end

      def widget_js
        <<-JS
          $('.iruby-file').change(function() {
            var field = this;
            var input = $(field);
            var file = field.files[0];

            function updateButtons() {
              var controls = $(field.form.elements);
              var pending = controls.filter(function() {
                return $(this).data('iruby-file-reader');
              });
              controls.filter('.iruby-button').prop('disabled', pending.length > 0);
            }

            input.removeData('iruby-value iruby-file-reader');
            if (!file) {
              field.setCustomValidity('');
              updateButtons();
              return;
            }

            var reader = new FileReader();
            input.data('iruby-file-reader', reader);
            field.setCustomValidity('Please wait for the file to finish loading.');
            updateButtons();

            reader.addEventListener('loadend', function() {
              if (input.data('iruby-file-reader') !== reader) return;

              input.removeData('iruby-file-reader');
              updateButtons();
              if (typeof reader.result === 'string') {
                field.setCustomValidity('');
                input.data('iruby-value', {
                  name: file.name,
                  data: reader.result
                });
              } else {
                field.setCustomValidity('Could not read the file. Select it again or clear the selection.');
                field.reportValidity();
              }
            });

            reader.readAsDataURL(file);
          });
        JS
      end

      field_template <<~'HTML'
        <input class="form-control iruby-file" data-iruby-key="<%= h(@key) %>" type="file" />
      HTML
    end
  end
end
