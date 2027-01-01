module IRuby
  module Utils
    def convert(object, options)
      Display.convert(object, options)
    end

    # Display the object, optionally with a string display ID for later updates.
    def display(obj, options = {}, display_id: nil, **format_options)
      publish_display(:display_data, obj, options, format_options, display_id) unless obj.nil?
    end

    # Update the displays associated with the given string display ID.
    def update_display(obj, options = {}, display_id:, **format_options)
      publish_display(:update_display_data, obj, options, format_options, display_id) unless obj.nil?
    end

    # Clear the output area
    def clear_output(wait=false)
      Display.clear_output(wait)
    end

    # Format the given object into HTML table
    def table(s, **options)
      html(HTML.table(s, **options))
    end

    # Treat the given string as LaTeX text
    def latex(s)
      convert(s, mime: 'text/latex')
    end
    alias tex latex

    # Format the given string of TeX equation into LaTeX text
    def math(s)
      convert("$$#{s}$$", mime: 'text/latex')
    end

    # Treat the given string as HTML
    def html(s)
      convert(s, mime: 'text/html')
    end

    # Treat the given string as JavaScript code
    def javascript(s)
      convert(s, mime: 'application/javascript')
    end

    # Treat the given string as SVG text
    def svg(s)
      convert(s, mime: 'image/svg+xml')
    end

    private

    def publish_display(message_type, obj, options, format_options, display_id)
      if message_type == :update_display_data || !display_id.nil?
        unless String === display_id && !display_id.empty?
          raise ArgumentError, 'display_id must be a non-empty String'
        end
      end

      unless format_options.empty?
        options = { format: options } if String === options
        options = options.merge(format_options)
      end

      session = Kernel.instance.session
      content = { data: Display.display(obj, options), metadata: {} }
      content[:transient] = { display_id: display_id } if display_id
      session.send(:publish, message_type, content)
      # Keep the kernel from displaying the result of Session#send.
      nil
    end
  end

  extend Utils
end
