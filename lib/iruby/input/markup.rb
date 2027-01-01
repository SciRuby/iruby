module IRuby
  module Input
    module Markup
      def h(value)
        ERB::Util.html_escape(value.to_s)
      end

      def attribute(name, value)
        return '' unless value
        raise ArgumentError, "Invalid attribute: #{name}" unless /\A[\w:.-]+\z/.match?(name.to_s)

        value = value.join(' ') if value.is_a?(Array)
        %( #{name}="#{h(value)}")
      end

      # Tag helpers for existing html blocks and custom widget_html methods.
      Raw = Class.new(String)

      def raw(value)
        Raw.new(value.to_s)
      end

      def text(value)
        rawtext(value.is_a?(Raw) ? value : h(value))
      end

      def rawtext(value)
        (@_markup ||= +'') << value.to_s
        nil
      end

      def widget(child, assigns = {})
        child = child.new(assigns) if child.is_a?(Class)
        rawtext(child.to_html)
      end

      VOID_TAGS = %w[area base br col embed hr img input link meta param source track wbr].freeze
      TAGS = %w[
        a abbr address article aside audio b blockquote button caption code colgroup
        data datalist dd del details div dl dt em fieldset figcaption figure footer form
        h1 h2 h3 h4 h5 h6 header i iframe ins kbd label legend li main mark meter nav
        ol optgroup option output p picture pre progress q s samp section select small
        script span strong style sub summary sup table tbody td textarea tfoot th thead time tr u ul video
      ].freeze

      (TAGS + VOID_TAGS).each do |tag|
        define_method(tag) do |value = nil, attributes = {}, &block|
          if value.is_a?(Hash)
            attributes = value
            value = nil
          end

          rawtext("<#{tag}")
          attributes.each { |name, item| rawtext(attribute(name, item)) }
          if VOID_TAGS.include?(tag)
            rawtext(' />')
          else
            rawtext('>')
            text(value) unless value.nil?
            block.call if block
            rawtext("</#{tag}>")
          end
        end
      end
    end
  end
end
