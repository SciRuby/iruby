require 'uri'

module IRuby
  module Input
    # Load the templates and register widget builders on first use.
    autoload :Builder, 'iruby/input/autoload'
    autoload :Widget, 'iruby/input/autoload'

    # FileReader.readAsDataURL sends the file contents as Base64.
    def self.decode_file_data(url)
      header = %r{
        \Adata:(?<type>[-\w.!$&^+#]+/[-\w.!$&^+#]+)?
        (?:;[-\w.+]+=[^;,]+)*;base64,
      }ix.match(url.to_s)
      raise URI::InvalidURIError, 'Invalid file data URL' unless header

      data = header.post_match.unpack1('m0')
      charset = header[0][/;charset=([^;]+)/i, 1]
      data.force_encoding(charset) if charset
      [header[:type] || 'text/plain', data]
    end

    def input prompt='Input'
      result = form{input label: prompt}
      result[:input] unless result.nil?
    end

    def password prompt='Password'
      result = form{password label: prompt}
      result[:password] unless result.nil?
    end

    def form &block
      builder = Builder.new(&block)
      form = InputForm.new(
        fields: builder.fields,
        buttons: builder.buttons
      )
      form.widget_display
      builder.process_result form.submit
    end

    def popup title='Input', &block
      builder = Builder.new(&block)
      form = InputForm.new fields: builder.fields
      popup = Popup.new(
        title: title,
        form: form,
        buttons: builder.buttons
      )
      popup.widget_display
      builder.process_result form.submit
    end
  end

  extend Input
end
