# =============================================================================
# Butterfly for Jekyll — tag plugins
# Liquid ports of hexo-theme-butterfly/scripts/tag/*.js. Tag names, argument
# syntax and generated HTML are identical so the same Markdown works on both.
# =============================================================================
require 'cgi'

module Jekyll
  module ButterflyTags
    def self.parse_args(markup)
      markup.to_s.strip.split(/\s+/).reject(&:empty?)
    end

    def self.comma_args(markup)
      markup.to_s.split(',').map(&:strip)
    end

    def self.render_md(site, text)
      converter = site.find_converter_instance(Jekyll::Converters::Markdown)
      converter.convert(text.to_s)
    end

    def self.site_of(context)
      context.registers[:site]
    end

    # --- note / subnote --------------------------------------------------------
    class Note < Liquid::Block
      STYLES = %w[flat modern simple disabled].freeze

      def initialize(tag_name, markup, tokens)
        super
        @args = ButterflyTags.parse_args(markup)
      end

      def render(context)
        site = ButterflyTags.site_of(context)
        args = @args.dup
        style = Butterfly.cfg(site, 'note', 'style') || 'flat'
        args.push(style) unless STYLES.include?(args[-1])
        icon = ''
        icon_arg = args[-2]
        if icon_arg && icon_arg.start_with?('fa')
          icon = "<i class=\"note-icon #{icon_arg}\"></i>"
          args[-2] = 'icon-padding'
        end
        "<div class=\"note #{args.join(' ')}\">#{icon}#{ButterflyTags.render_md(site, super)}</div>"
      end
    end

    # --- tabs / subtabs / subsubtabs ------------------------------------------
    class Tabs < Liquid::Block
      TAB_RE = /<!--\s*tab (.*?)\s*-->\n([\w\W\s\S]*?)<!--\s*endtab\s*-->/

      def initialize(tag_name, markup, tokens)
        super
        @name, @active = ButterflyTags.comma_args(markup)
      end

      def render(context)
        site = ButterflyTags.site_of(context)
        content = super
        matches = content.scan(TAB_RE)
        tab_name = @name.nil? || @name.empty? ? 'tab' : @name
        tab_active = Float(@active || 0, exception: false).to_i || 0
        nav = +''
        body = +''
        no_default = true
        matches.each_with_index do |(caption_raw, body_md), idx|
          tab_id = idx + 1
          caption, icon = caption_raw.to_s.split('@', 2)
          icon = icon.to_s.strip
          post = ButterflyTags.render_md(site, body_md).strip
          cap = caption.to_s.strip
          cap = "#{tab_name} #{tab_id}" if cap.empty? && icon.empty?
          icon_html = icon.empty? ? '' : "<i class=\"#{icon}\"></i>"
          active = (tab_active.positive? && tab_active == tab_id) || (tab_active.zero? && tab_id == 1) ? ' active' : ''
          no_default = false unless active.empty?
          nav << "<button type=\"button\" class=\"tab#{active}\">#{icon_html}#{cap}</button>"
          body << "<div class=\"tab-item-content#{active}\">#{post}</div>"
        end
        to_top = '<div class="tab-to-top"><button type="button" aria-label="scroll to top">' \
                 '<i class="fas fa-arrow-up"></i></button></div>'
        "<div class=\"tabs\"><div class=\"nav-tabs#{no_default ? ' no-default' : ''}\">#{nav}</div>" \
          "<div class=\"tab-contents\">#{body}</div>#{to_top}</div>"
      end
    end

    # --- timeline --------------------------------------------------------------
    class Timeline < Liquid::Block
      TL_RE = /<!--\s*timeline\s*(.*?)\s*-->\n([\s\S]*?)<!--\s*endtimeline\s*-->/

      def initialize(tag_name, markup, tokens)
        super
        @text, @color = ButterflyTags.comma_args(markup)
      end

      def render(context)
        site = ButterflyTags.site_of(context)
        content = super
        headline = ''
        if @text && !@text.empty?
          headline = "<div class='timeline-item headline'>" \
                     "<div class='timeline-item-title'>" \
                     "<div class='item-circle'>#{ButterflyTags.render_md(site, @text)}</div>" \
                     '</div></div>'
        end
        items = content.scan(TL_RE).map do |title, body|
          "<div class='timeline-item'>" \
            "<div class='timeline-item-title'>" \
            "<div class='item-circle'>#{ButterflyTags.render_md(site, title)}</div>" \
            '</div>' \
            "<div class='timeline-item-content'>#{ButterflyTags.render_md(site, body)}</div>" \
            '</div>'
        end.join
        "<div class=\"timeline #{@color}\">#{headline}#{items}</div>"
      end
    end

    # --- btn -------------------------------------------------------------------
    class Btn < Liquid::Tag
      def initialize(tag_name, markup, tokens)
        super
        @url, @text, @icon, @option = ButterflyTags.comma_args(markup)
      end

      def render(context)
        site = ButterflyTags.site_of(context)
        url = Butterfly.url_for(site, @url.to_s)
        icon_html = @icon && !@icon.empty? ? "<i class=\"#{CGI.escapeHTML(@icon)}\"></i>" : ''
        text_html = @text && !@text.empty? ? "<span>#{CGI.escapeHTML(@text)}</span>" : ''
        "<a class=\"btn-beautify #{CGI.escapeHTML(@option.to_s)}\" href=\"#{url}\" " \
          "title=\"#{CGI.escapeHTML(@text.to_s)}\">#{icon_html}#{text_html}</a>"
      end
    end

    # --- label -----------------------------------------------------------------
    class Label < Liquid::Tag
      def initialize(tag_name, markup, tokens)
        super
        @text, @color = markup.to_s.strip.split(/\s+/, 2)
      end

      def render(_context)
        color = @color.nil? || @color.empty? ? 'default' : @color
        "<mark class=\"hl-label #{color}\">#{@text}</mark>"
      end
    end

    # --- hide / hideInline / hideBlock / hideToggle ---------------------------
    module HideStyle
      def generate_style(bg, color)
        style = +'style="'
        style << "background-color: #{bg};" if bg
        style << "color: #{color}" if color
        style << '"'
      end
    end

    class HideInline < Liquid::Tag
      include HideStyle

      def initialize(tag_name, markup, tokens)
        super
        @content, @display, @bg, @color = ButterflyTags.comma_args(markup)
      end

      def render(_context)
        @display = 'Click' if @display.nil? || @display.empty?
        style = generate_style(@bg, @color)
        "<span class=\"hide-inline\"><button type=\"button\" class=\"hide-button\" #{style}>" \
          "#{@display}</button><span class=\"hide-content\">#{@content}</span></span>"
      end
    end

    class HideBlock < Liquid::Block
      include HideStyle

      def initialize(tag_name, markup, tokens)
        super
        @display, @bg, @color = ButterflyTags.comma_args(markup)
      end

      def render(context)
        @display = 'Click' if @display.nil? || @display.empty?
        style = generate_style(@bg, @color)
        rendered = ButterflyTags.render_md(ButterflyTags.site_of(context), super)
        "<div class=\"hide-block\"><button type=\"button\" class=\"hide-button\" #{style}>#{@display}</button>" \
          "<div class=\"hide-content\">#{rendered}</div></div>"
      end
    end

    class HideToggle < Liquid::Block
      include HideStyle

      def initialize(tag_name, markup, tokens)
        super
        @display, @bg, @color = ButterflyTags.comma_args(markup)
      end

      def render(context)
        style = generate_style(@bg, @color)
        border = @bg ? "style=\"border: 1px solid #{@bg}\"" : ''
        rendered = ButterflyTags.render_md(ButterflyTags.site_of(context), super)
        "<details class=\"toggle\" #{border}><summary class=\"toggle-button\" #{style}>#{@display}</summary>" \
          "<div class=\"toggle-content\">#{rendered}</div></details>"
      end
    end

    # --- inlineImg -------------------------------------------------------------
    class InlineImg < Liquid::Tag
      def initialize(tag_name, markup, tokens)
        super
        @img, @height = ButterflyTags.comma_args(markup)
      end

      def render(context)
        src = Butterfly.url_for(ButterflyTags.site_of(context), @img.to_s)
        style = @height && !@height.empty? ? "style=\"height:#{@height}\"" : ''
        "<img class=\"inline-img\" src=\"#{src}\" #{style} />"
      end
    end

    # --- gallery / galleryGroup ------------------------------------------------
    class Gallery < Liquid::Block
      IMAGE_RE = /!\[(.*?)\]\((.*?)\s*(?:\"(.*?)\")?\)/.freeze
      DEFAULT_LIMIT = 10
      DEFAULT_FIRST = 4

      def initialize(tag_name, markup, tokens)
        super
        @args = ButterflyTags.comma_args(markup)
      end

      def render(context)
        site = ButterflyTags.site_of(context)
        if @args[0] == 'url'
          _type, data, button, limit, first = @args
          html('url', Butterfly.url_for(site, data.to_s), button, limit, first)
        else
          button, limit, first = @args
          images = super.scan(IMAGE_RE).map { |alt, url, title| { url: url, alt: alt, title: title } }
          html('data', Butterfly.safe_json(images), button, limit, first)
        end
      end

      def html(type, data, button, limit, first)
        button = 'false' if button.nil? || button.empty?
        limit = DEFAULT_LIMIT.to_s if limit.nil? || limit.empty?
        first = DEFAULT_FIRST.to_s if first.nil? || first.empty?
        "<div class=\"gallery-container\" data-type=\"#{type}\" data-button=\"#{button}\" " \
          "data-limit=\"#{limit}\" data-first=\"#{first}\">\n" \
          "    <div class=\"gallery-items\">#{data}</div>\n  </div>"
      end
    end

    class GalleryGroup < Liquid::Tag
      def initialize(tag_name, markup, tokens)
        super
        @name, @descr, @url, @img = markup.to_s.strip.split(/\s+/)
      end

      def render(context)
        site = ButterflyTags.site_of(context)
        "<figure class=\"gallery-group\">\n" \
          "    <img class=\"gallery-group-img no-lightbox\" src='#{Butterfly.url_for(site, @img.to_s)}' alt=\"Group Image Gallery\">\n" \
          "    <figcaption>\n" \
          "      <div class=\"gallery-group-name\">#{@name}</div>\n" \
          "      <p>#{@descr}</p>\n" \
          "      <a href='#{Butterfly.url_for(site, @url.to_s)}'></a>\n" \
          "    </figcaption>\n  </figure>"
      end
    end

    # --- mermaid (code block passthrough; rendered client-side by Butterfly) --
    class Mermaid < Liquid::Block
      def render(context)
        content = super.strip
        "<pre class=\"mermaid-wrapper\"><code class=\"mermaid\">#{CGI.escapeHTML(content)}</code></pre>"
      end
    end
  end
end

Liquid::Template.register_tag('note', Jekyll::ButterflyTags::Note)
Liquid::Template.register_tag('subnote', Jekyll::ButterflyTags::Note)
Liquid::Template.register_tag('tabs', Jekyll::ButterflyTags::Tabs)
Liquid::Template.register_tag('subtabs', Jekyll::ButterflyTags::Tabs)
Liquid::Template.register_tag('subsubtabs', Jekyll::ButterflyTags::Tabs)
Liquid::Template.register_tag('timeline', Jekyll::ButterflyTags::Timeline)
Liquid::Template.register_tag('btn', Jekyll::ButterflyTags::Btn)
Liquid::Template.register_tag('label', Jekyll::ButterflyTags::Label)
Liquid::Template.register_tag('hideInline', Jekyll::ButterflyTags::HideInline)
Liquid::Template.register_tag('hideBlock', Jekyll::ButterflyTags::HideBlock)
Liquid::Template.register_tag('hideToggle', Jekyll::ButterflyTags::HideToggle)
Liquid::Template.register_tag('inlineImg', Jekyll::ButterflyTags::InlineImg)
Liquid::Template.register_tag('gallery', Jekyll::ButterflyTags::Gallery)
Liquid::Template.register_tag('galleryGroup', Jekyll::ButterflyTags::GalleryGroup)
Liquid::Template.register_tag('mermaid', Jekyll::ButterflyTags::Mermaid)