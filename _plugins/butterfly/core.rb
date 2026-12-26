# =============================================================================
# Butterfly for Jekyll — core helpers
# Ruby ports of the helpers in hexo-theme-butterfly/scripts/ and hexo-util that
# the templates depend on. Output is byte-compatible with the Hexo version.
# =============================================================================
require 'cgi'
require 'json'

module Butterfly
  module_function

  # Liquid hands filters `Jekyll::Drops::*` (which hide `config`, `source`, …).
  # Unwrap to the real object so helpers can use the full API.
  def resolve_site(site)
    return site if site.nil? || !site.respond_to?(:instance_variable_get)
    obj = site.instance_variable_get(:@obj) if site.class.name.to_s.start_with?('Jekyll::Drops')
    obj || site
  end

  # Read a field from a Drop, a Document or a plain Hash. Prefer the data hash
  # so deprecated Document accessors (e.g. #description) are never invoked.
  def field(obj, key)
    return nil if obj.nil?
    return obj[key] if obj.is_a?(Hash)
    val = obj[key] if obj.respond_to?(:[])
    return val unless val.nil?
    obj.public_send(key) if obj.respond_to?(key)
  rescue StandardError
    obj.respond_to?(:[]) ? obj[key] : nil
  end

  # --- Config -----------------------------------------------------------------
  # Deep merge of theme defaults with the user's `_data/butterfly.yml`.
  def config(site)
    site = resolve_site(site)
    @config_cache ||= {}
    @config_cache[site.source] ||= deep_merge(default_config, site.data['butterfly'] || {})
  end

  def reset_cache!
    @config_cache = nil
    @category_tree = nil
    @tag_cloud_cache = nil
  end

  def default_config
    {
      'nav' => { 'fixed' => false, 'display_title' => true, 'display_post_title' => true },
      'code_blocks' => { 'copy' => true, 'language' => true, 'shrink' => false },
      'cover' => { 'index_enable' => true, 'aside_enable' => true, 'archives_enable' => true },
      'post_meta' => {
        'page' => { 'date_type' => 'created', 'categories' => true, 'tags' => false, 'label' => true },
        'post' => { 'date_type' => 'both', 'categories' => true, 'tags' => true, 'label' => true }
      },
      'index_layout' => 3,
      'index_post_content' => { 'method' => 3, 'length' => 500 },
      'aside' => { 'enable' => true, 'button' => true, 'display' => {} },
      'toc' => { 'post' => true, 'page' => false, 'number' => true, 'expand' => false },
      'darkmode' => { 'enable' => false, 'button' => true },
      'search' => { 'use' => nil },
      'comments' => { 'use' => [] },
      'footer' => { 'owner' => { 'enable' => true }, 'copyright' => { 'enable' => true, 'version' => true } },
      'CDN' => { 'third_party_provider' => 'unpkg', 'version' => true },
      'error_img' => {},
      'menu' => {}, 'social' => {},
      'asset' => {
        'main_css' => '/css/index.css', 'utils' => '/js/utils.js', 'main' => '/js/main.js',
        'local_search' => '/js/search/local-search.js', 'translate' => nil, 'tw_cn' => '/js/tw_cn.js'
      }
    }
  end

  def deep_merge(base, override)
    base.merge(override) do |_k, a, b|
      a.is_a?(Hash) && b.is_a?(Hash) ? deep_merge(a, b) : b
    end
  end

  def cfg(site, *keys)
    keys.reduce(config(site)) do |acc, k|
      break nil unless acc.is_a?(Hash)
      acc[k.to_s]
    end
  end

  # --- i18n (Hexo `_p()`) -----------------------------------------------------
  def lang_data(site)
    site = resolve_site(site)
    lang = site.config['lang'] || site.config['language'] || 'default'
    data = site.data['languages'] || {}
    data[lang] || data[lang.to_s.downcase] || data['default'] || {}
  end

  # Translate + printf-style substitution (Hexo's `_p('key', a, b, c)`).
  def t(site, key, *args)
    str = key.to_s.split('.').reduce(lang_data(site)) do |acc, k|
      acc.is_a?(Hash) ? acc[k] : nil
    end
    str = key.to_s if str.nil?
    str = str.to_s
    args.each { |a| str = str.sub('%s', a.to_s) }
    str
  end

  # --- Dates ------------------------------------------------------------------
  # Hexo `date_xml`: UTC ISO-8601 with milliseconds, e.g. 2025-01-15T02:30:00.000Z
  def date_xml(time)
    return '' if time.nil?
    time.getutc.strftime('%Y-%m-%dT%H:%M:%S.000Z')
  end

  def date_format(time, fmt)
    return '' if time.nil?
    time.strftime(fmt.to_s)
  end

  # Hexo `full_date(date)`: date + time in site timezone
  def full_date(time, site)
    site = resolve_site(site)
    date_format(time, site.config['full_date_format'] || '%Y-%m-%d %H:%M:%S')
  end

  # Hexo runtime_date `2024/01/01` -> Date in site timezone -> XML
  def parse_runtime_date(str)
    return nil if str.nil? || str.to_s.empty?
    y, m, d = str.to_s.split(%r{[/-]}).map(&:to_i)
    Date.new(y, m, d).to_time
  end

  # --- Text helpers (hexo-util) -----------------------------------------------
  # Port of hexo-util's `striptags` state machine: strips tags & comments only.
  def strip_html(html)
    html = html.to_s
    out = +''
    state = :plain
    tag = +''
    loop do
      case state
      when :plain
        i = html.index('<')
        if i.nil?
          out << html
          break
        end
        out << html[0, i]
        html = html[i..]
        state = :tag
        tag = +'<'
        html = html[1..]
      when :tag
        # comment
        if html.start_with?('!--')
          j = html.index('-->')
          html = j ? html[(j + 3)..] : ''
          state = :plain
          next
        end
        j = index_outside_quotes(html, '>')
        if j.nil?
          break
        end
        html = html[(j + 1)..]
        state = :plain
      end
    end
    out
  end

  def index_outside_quotes(str, ch)
    quote = nil
    str.each_char.with_index do |c, i|
      if quote
        quote = nil if c == quote
      elsif c == '"' || c == "'"
        quote = c
      elsif c == ch
        return i
      end
    end
    nil
  end

  # hexo-util truncate (no separator): str[0, length - 3] + '...'
  def truncate(str, length)
    str = str.to_s
    return str if str.length < length
    "#{str[0, length - 3]}..."
  end

  def truncate_content(content, length)
    truncate(strip_html(content).gsub("\n", ' '), length)
  end

  # Content as HTML. A neighbouring post may not have been converted yet when
  # the current one renders (its `content` is still raw Markdown) — convert it.
  def rendered_content(obj, site)
    c = field(obj, 'content').to_s
    html_block = %r{<(?:p|h[1-6]|div|span|ul|ol|li|table|figure|blockquote|pre|code|a)}i
    return c if c.empty? || c =~ html_block
    site = resolve_site(site)
    return c unless site.respond_to?(:find_converter_instance)
    site.find_converter_instance(Jekyll::Converters::Markdown).convert(c)
  rescue StandardError
    c
  end

  # `scripts/common/postDesc.js`
  def post_desc(post, site)
    return field(post, 'postDesc') if field(post, 'postDesc')
    method = cfg(site, 'index_post_content', 'method')
    length = cfg(site, 'index_post_content', 'length') || 500
    return nil if method == false || method.nil?
    description = field(post, 'description')
    content = rendered_content(post, site)
    case method
    when 1 then description
    when 2 then description || truncate_content(content, length)
    else truncate_content(content, length)
    end
  end

  # --- Word count (`scripts/helpers/page.js`) ---------------------------------
  CHAR_RANGE = /[\u4e00-\u9fff\u3400-\u4dbf\uf900-\ufaff\u3040-\u309f\u30a0-\u30ff\uac00-\ud7af\u1100-\u11ff]/

  def count_words(text)
    return 0 if text.nil? || text.empty?
    text = text.to_s
    chars = text.scan(CHAR_RANGE).length
    remaining = text.gsub(CHAR_RANGE, ' ').strip
    words = remaining.empty? ? 0 : remaining.split(/\s+/).length
    chars + words
  end

  def format_count(num)
    num >= 100_000 ? "#{(num / 1000.0).round}k" : num
  end

  def wordcount(content)
    format_count(count_words(strip_html(content.to_s)))
  end

  def min2read(content)
    text = strip_html(content.to_s)
    chars = text.scan(CHAR_RANGE).length
    remaining = text.gsub(CHAR_RANGE, ' ').strip
    words = remaining.empty? ? 0 : remaining.split(/\s+/).length
    minutes = (chars / 300.0 + words / 160.0).ceil
    minutes < 1 ? 1 : minutes
  end

  def totalcount(posts)
    total = posts.sum { |p| count_words(strip_html(field(p, 'content').to_s)) }
    format_count(total)
  end

  # --- Images / backgrounds (`getBgPath`) -------------------------------------
  COLOR_RE = /\A(#|rgb|rgba|hsl|hsla)/i
  ABS_URL_RE = /\A([a-z][a-z\d+.-]*:)?\/\//i
  REL_URL_RE = /\A(\.\/|\.\.\/|\/|[^\/]+\/).*\z/
  FILE_RE = /\.(png|jpg|jpeg|gif|bmp|webp|svg|tiff)\z/i
  IMG_EXT_RE = /\.(png|jpe?g|gif|svg|webp|avif)(\?.*)?\z/i
  REMOTE_RE = /\A(?:https?:)?\/\//i
  DATA_RE = /\Adata:image\//i

  def image?(value)
    value.is_a?(String) && (REMOTE_RE =~ value || DATA_RE =~ value || IMG_EXT_RE =~ value)
  end

  def url_for(site, path)
    return '' if path.nil?
    site = resolve_site(site)
    base = site&.config&.[]('baseurl') || ''
    path = path.to_s
    return path if path.start_with?('http://', 'https://', '//', 'mailto:') || path.start_with?('#')
    # Hexo's url_for prefixes the site root ("/") for site-relative paths
    path = "/#{path}" unless path.start_with?('/')
    "#{base}#{path}"
  end

  def get_bg_path(site, path)
    return '' if path.nil? || path.to_s.empty?
    if COLOR_RE =~ path.to_s
      "background-color: #{path};"
    elsif ABS_URL_RE =~ path.to_s || REL_URL_RE =~ path.to_s || FILE_RE =~ path.to_s
      "background-image: url(#{url_for(site, path)});"
    else
      "background: #{path};"
    end
  end

  # --- URLs -------------------------------------------------------------------
  # Encode a path segment the way Hexo (encodeURL) does: keep unreserved chars,
  # encode spaces as %20 and non-ASCII as UTF-8 percent escapes.
  def encode_url(path)
    path.to_s.split('/').map { |seg| encode_segment(seg) }.join('/')
  end

  def encode_segment(seg)
    return seg if seg.empty?
    seg.gsub(/[^A-Za-z0-9\-_.~!$&'()*+,;=:@]/) { |c| CGI.escape(c).sub('+', '%20') }
  end

  def strip_index(url)
    url.to_s.sub(%r{/index\.html\z}, '/')
  end

  def post_url(post)
    strip_index(field(post, 'url').to_s)
  end

  def tag_url(site, tag)
    site = resolve_site(site)
    dir = site.config['tag_dir'] || 'tags'
    "#{dir}/#{encode_url(tag)}/"
  end

  def category_url(site, path)
    site = resolve_site(site)
    dir = site.config['category_dir'] || 'categories'
    "#{dir}/#{path.map { |s| encode_url(s) }.join('/')}/"
  end

  def archive_url(site, year = nil, month = nil)
    site = resolve_site(site)
    dir = site.config['archive_dir'] || 'archives'
    url = "#{dir}/"
    url += "#{year}/" if year
    url += format('%02d/', month) if month
    url
  end

  # --- Categories (Hexo nested category semantics) ---------------------------
  # In Hexo, `categories: [A, B]` means A > B (a hierarchy). Build the tree.
  def category_tree(site)
    @category_tree ||= build_category_tree(site)
  end

  CategoryNode = Struct.new(:name, :path, :depth, :count, :children, :parent_path)

  def build_category_tree(site)
    site = resolve_site(site)
    nodes = {}
    site.posts.docs.each do |p|
      cats = Array(p.data['categories'])
      cats.each_with_index do |_c, i|
        path = cats[0..i]
        key = path.join('/')
        node = (nodes[key] ||= CategoryNode.new(cats[i], path, i, 0, [], i.zero? ? nil : cats[0...i].join('/')))
        node.count += 1
      end
    end
    # attach children
    roots = []
    nodes.each_value do |n|
      if n.parent_path
        nodes[n.parent_path].children << n
      else
        roots << n
      end
    end
    sort_fn = ->(a, b) { a.name <=> b.name }
    roots.sort!(&sort_fn)
    nodes.each_value { |n| n.children.sort!(&sort_fn) }
    { roots: roots, all: nodes }
  end

  # Posts belonging to category path (exact match in Hexo's category generator)
  def posts_for_category(site, path)
    resolve_site(site).posts.docs.select { |p| Array(p.data['categories'])[0, path.size] == path }
  end

  def posts_for_tag(site, tag)
    resolve_site(site).posts.docs.select { |p| Array(p.data['tags']).include?(tag) }
  end

  # Sorted newest-first, Hexo default `-date`
  def sorted_posts(posts)
    posts.sort_by { |p| [-p.date.to_i, p.data['title'].to_s] }
  end

  def sorted_posts_with_sticky(posts)
    posts.sort_by { |p| [-(p.data['sticky'] || 0), -p.date.to_i] }
  end

  # --- JSON for <script> ------------------------------------------------------
  def safe_json(obj)
    JSON.generate(obj).gsub('<', '\\u003c').gsub('>', '\\u003e').gsub("\u2028", '\\u2028').gsub("\u2029", '\\u2029')
  end

  def escape_html(str)
    CGI.escapeHTML(str.to_s)
  end

  def html_attr(str)
    CGI.escapeHTML(str.to_s).gsub("'", '&#39;')
  end
end