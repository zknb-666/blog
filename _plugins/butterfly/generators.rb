# =============================================================================
# Butterfly for Jekyll — page generators
# Reproduces Hexo's routing so URLs match the original one-to-one:
#   /                      /page/2/                    (index, paginated)
#   /archives/             /archives/page/2/
#   /archives/2025/        /archives/2025/page/2/      /archives/2025/01/
#   /tags/<tag>/           /tags/<tag>/page/2/
#   /categories/<a/b>/     /categories/<a/b>/page/2/   (nested categories)
#   /search.xml                                           (local search index)
# =============================================================================
require 'cgi'

module Butterfly
  # Paginator HTML (Hexo `paginator()` helper with Butterfly's options)
  module Paginator
    class << self
      def render(base, format, current, total, opts = {})
        mid_size = opts.fetch(:mid_size, 1)
        end_size = opts.fetch(:end_size, 1)
        prev_next = opts.fetch(:prev_next, true)
        prev_text = opts.fetch(:prev_text, 'Prev')
        next_text = opts.fetch(:next_text, 'Next')
        return '' if total < 2 || current.zero?
        link = ->(i) { i == 1 ? base : "#{base}#{format.gsub('%d', i.to_s)}" }
        tags = []
        if prev_next && current > 1
          tags << "<a class=\"extend prev\" rel=\"prev\" href=\"#{link.call(current - 1)}\">#{prev_text}</a>"
        end
        left_end = [end_size, current - 1].min
        right_end = [total - end_size + 1, current + 1].max
        left_mid = [left_end + 1, current - mid_size].max
        right_mid = [right_end - 1, current + mid_size].min
        space = '<span class="space">&hellip;</span>'
        (1..left_end).each { |i| tags << page_tag(i, current, link) }
        tags << space if left_mid - left_end > 1
        (left_mid...current).each { |i| tags << page_tag(i, current, link) }
        tags << page_tag(current, current, link)
        ((current + 1)..right_mid).each { |i| tags << page_tag(i, current, link) }
        tags << space if right_end - right_mid > 1
        (right_end..total).each { |i| tags << page_tag(i, current, link) }
        if prev_next && current < total
          tags << "<a class=\"extend next\" rel=\"next\" href=\"#{link.call(current + 1)}\">#{next_text}</a>"
        end
        tags.join('')
      end

      def page_tag(i, current, link)
        if i == current
          "<span class=\"page-number current\">#{i}</span>"
        else
          "<a class=\"page-number\" href=\"#{link.call(i)}\">#{i}</a>"
        end
      end
    end
  end

  # search.xml — same shape as hexo-generator-search
  module_function

  def search_xml(site)
    posts = sorted_posts(site.posts.docs)
    out = +%(<?xml version="1.0" encoding="utf-8"?>\n<search> \n)
    posts.each do |p|
      url = url_for(site, post_url(p))
      title = escape_html(p.data['title'].to_s)
      content = p.content.to_s
      cats = Array(p.data['categories']).map { |c| "\n          <category> #{escape_html(c.to_s)} </category>\n      " }
      tags = Array(p.data['tags']).map { |tg| "\n            <tag> #{escape_html(tg.to_s)} </tag>\n        " }
      out << "  \n    \n    <entry>\n      <title>#{title}</title>\n      <link href=\"#{url}\"/>\n" \
             "      <url>#{url}</url>\n      \n        <content type=\"html\"><![CDATA[#{content}]]></content>\n      \n      "
      out << "<categories>#{cats.join}#{cats.empty? ? '' : "\n      "}</categories>" unless cats.empty?
      out << "\n      \n      " if cats.empty?
      out << "  \n        <tags>#{tags.join}#{tags.empty? ? '' : "\n        "}</tags>\n      " unless tags.empty?
      out << "\n    </entry>\n    \n    \n"
    end
    out << "  \n</search>\n"
    out
  end
end

module Jekyll
  module ButterflyPlugin
    # A generated page. `data` is exposed to Liquid as `page.*`.
    class GeneratedPage < Jekyll::Page
      def initialize(site, dir, name, layout, data = {})
        @site = site
        @base = site.source
        @dir = dir
        @name = name
        @path = File.join(dir, name)
        self.process(name)
        @data = data.merge('layout' => layout)
        self.data = @data
      end

      def read_yaml(*)
        nil
      end
    end

    # `data['paginator']` consumed by layouts via `page.paginator`
    def self.paginator_for(posts, current, total, base, format, opts_total = nil)
      opts_total ||= posts.length
      {
        'posts' => posts,
        'total' => total,
        'total_posts' => opts_total,
        'current' => current,
        'prev' => current > 1 ? current - 1 : 0,
        'next' => current < total ? current + 1 : 0,
        'prev_link' => current > 1 ? paginated_path(base, format, current - 1) : '',
        'next_link' => current < total ? paginated_path(base, format, current + 1) : '',
        'base' => base,
        'format' => format
      }
    end

    def self.paginated_path(base, format, num)
      num == 1 ? base : "#{base}#{format.gsub('%d', num.to_s)}"
    end

    def self.paginate_html(current, total, base, format)
      ::Butterfly::Paginator.render(
        base, format, current, total,
        prev_text: '<i class="fas fa-chevron-left fa-fw"></i>',
        next_text: '<i class="fas fa-chevron-right fa-fw"></i>',
        mid_size: 1
      )
    end

    class ListPagesGenerator < Jekyll::Generator
      safe true
      priority :high

      def generate(site)
        ::Butterfly.reset_cache!
        @site = site
        @config = site.config
        @posts = ::Butterfly.sorted_posts_with_sticky(site.posts.docs)
        @page_fmt = "#{@config['pagination_dir'] || 'page'}/%d/"
        generate_home
        generate_archives
        generate_tags
        generate_categories
      end

      private

      def add_page(dir, layout, data)
        page = GeneratedPage.new(@site, dir, 'index.html', layout, data)
        @site.pages << page
        page
      end

      def chunks(list, size)
        size.to_i <= 0 ? [list] : list.each_slice(size.to_i).to_a
      end

      def per_page_for(layout)
        key = { 'home' => 'index_posts_per_page', 'archive' => 'archive_per_page',
                'tag' => 'tag_per_page', 'category' => 'category_per_page' }[layout]
        (@config[key] if key) || @config['per_page'] || 10
      end

      def emit(dir, layout, posts, base, extra = {}, html_fmt = nil)
        parts = chunks(posts, per_page_for(layout))
        parts.each_with_index do |part, idx|
          current = idx + 1
          page_dir = current == 1 ? dir : File.join(dir, @page_fmt.gsub('%d', current.to_s))
          pag = ::Jekyll::ButterflyPlugin.paginator_for(part, current, parts.length, base, @page_fmt, posts.length)
          pag['html'] = ::Jekyll::ButterflyPlugin.paginate_html(current, parts.length, base, html_fmt || @page_fmt)
          add_page(page_dir, layout, extra.merge('paginator' => pag))
        end
      end

      def generate_home
        # Hexo: options.format = 'page/%d/#content-inner' for the home paginator
        emit('', 'home', @posts, '/', {}, "#{@config['pagination_dir'] || 'page'}/%d/#content-inner")
      end

      def generate_archives
        dir = @config['archive_dir'] || 'archives'
        emit(dir, 'archive', @posts, "#{dir}/")
        @posts.group_by { |p| p.date.year }.sort_by { |y, _| -y }.each do |year, list|
          emit("#{dir}/#{year}", 'archive', list, "#{dir}/#{year}/", 'archive_year' => year)
          list.group_by { |p| p.date.month }.sort_by { |m, _| -m }.each do |month, mlist|
            mdir = format('%02d', month)
            emit("#{dir}/#{year}/#{mdir}", 'archive', mlist, "#{dir}/#{year}/#{mdir}/",
                 'archive_year' => year, 'archive_month' => month)
          end
        end
      end

      def generate_tags
        dir = @config['tag_dir'] || 'tags'
        @posts.flat_map { |p| Array(p.data['tags']) }.uniq.sort.each do |tag|
          list = ::Butterfly.sorted_posts(@posts.select { |p| Array(p.data['tags']).include?(tag) })
          # On-disk directory keeps the raw UTF-8 name (like Hexo); links are percent-encoded.
          emit("#{dir}/#{tag}", 'tag', list, "#{dir}/#{tag}/", 'tag' => tag)
        end
      end

      def generate_categories
        dir = @config['category_dir'] || 'categories'
        ::Butterfly.category_tree(@site)[:all].keys.sort.each do |path|
          parts = path.split('/')
          list = ::Butterfly.sorted_posts(::Butterfly.posts_for_category(@site, parts))
          seg = parts.join('/')
          emit("#{dir}/#{seg}", 'category', list, "#{dir}/#{seg}/",
               'category' => parts.last, 'category_path' => parts)
        end
      end
    end

    class SearchIndexGenerator < Jekyll::Generator
      safe true
      priority :low

      def generate(site)
        site.pages << SearchIndex.new(site, '', 'search.xml')
      end
    end

    # Plain XML page rendered in Ruby (no Liquid) so CDATA stays intact.
    # Jekyll 4.4 renders pages through `document.renderer.run`, so we supply a
    # tiny renderer that returns the XML directly.
    class SearchIndex < Jekyll::PageWithoutAFile
      # Inherit the real renderer so `converters` & friends keep working; only
      # `run` is replaced (it normally renders Liquid + layouts).
      class XmlRenderer < Jekyll::Renderer
        def run
          ::Butterfly.search_xml(site)
        end
      end

      def initialize(site, dir, name)
        super(site, site.source, '', name)
        @path = File.join(dir, name)
        self.data['layout'] = nil
        self.data['sitemap'] = false
      end

      def output_ext
        '.xml'
      end

      def renderer
        @renderer ||= XmlRenderer.new(site, self, nil)
      end
    end

    # Derived post fields Hexo injects via its `post` generator / random_cover.
    class PostEnricher < Jekyll::Generator
      safe true
      priority :highest

      def generate(site)
        ::Butterfly.reset_cache!
        # Hexo walks posts newest-first (scripts/filters/random_cover.js), so
        # `prev` is the NEWER neighbour and `next` the OLDER one.
        posts = site.posts.docs.sort_by(&:date).reverse
        covers = Array(::Butterfly.cfg(site, 'cover', 'default_cover'))
        posts.each_with_index do |p, i|
          d = p.data
          cover = d['cover']
          cover = (covers.length == 1 ? covers[0] : covers[i % covers.length]) if cover.nil? && !covers.empty?
          d['cover'] = cover
          d['cover_type'] = ::Butterfly.image?(cover) ? 'img' : nil if cover
          d['updated_time'] = d['updated'] || p.date
          d['prev_post'] = i.positive? ? posts[i - 1] : nil
          d['next_post'] = i < posts.length - 1 ? posts[i + 1] : nil
        end
      end
    end
  end
end