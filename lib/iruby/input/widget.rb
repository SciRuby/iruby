require 'erb'
require 'iruby/input/markup'

module IRuby
  module Input
    class Widget
      include Markup

      REQUIRED = Object.new.freeze

      def self.parameters
        @parameters ||= self == Widget ? {} : superclass.parameters.dup
      end

      def self.needs(*required, **defaults)
        required.each { |name| parameters[name] = REQUIRED }
        parameters.merge!(defaults)
      end

      needs key: nil

      def initialize(assigns = {}, &block)
        unknown = assigns.keys - self.class.parameters.keys
        raise ArgumentError, "Unknown parameters: #{unknown.join(', ')}" unless unknown.empty?

        self.class.parameters.each do |name, default|
          value = assigns.fetch(name) do
            raise ArgumentError, "Missing parameter: #{name}" if default.equal?(REQUIRED)
            default.dup
          end
          instance_variable_set("@#{name}", value)
        end
        @_html_block = block
      end

      def self.template(source)
        define_template('widget_html', source)
      end

      def self.define_template(name, source)
        # Let tag helpers and ERB append to the same output buffer.
        ERB.new("<% with_markup(_erbout) do %>#{source.chomp}<% end %>").def_method(self, name)
      end
      private_class_method :define_template

      def widget_js; end
      def widget_css; end

      def widget_html
        instance_eval(&@_html_block) if @_html_block
        nil
      end

      def content; widget_html; end

      def to_html
        result = content
        @_markup || result.to_s
      ensure
        @_markup = nil
      end

      def self.builder method, &block
        Builder.instance_eval do
          define_method method, &block
        end
      end

      def widget_join method, *args
        strings = args.map do |arg|
          arg.is_a?(String) ? arg : arg.send(method)
        end
        strings.uniq.join("\n")
      end

      def widget_display
        IRuby.display(IRuby.html("<style>#{widget_css}</style>"))
        IRuby.display(IRuby.html(to_html))
        IRuby.display(IRuby.javascript(widget_js))
      end

      private

      def with_markup(buffer)
        previous = @_markup
        @_markup = buffer
        yield
      ensure
        @_markup = previous
      end
    end
  end
end
