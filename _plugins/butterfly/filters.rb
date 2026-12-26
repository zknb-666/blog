# =============================================================================
# Butterfly for Jekyll — Liquid filters
# Each filter mirrors a Hexo helper used by the Pug templates.
# =============================================================================
require 'cgi'
require 'json'

module Jekyll
  # Filters call `Butterfly.*` explicitly (no `include`): Butterfly defines
  # helpers like `truncate`/`strip_html` that must not shadow Liquid's own.
  module ButterflyFilters

    # Access the merged theme config: {{ site | bf_cfg: 'aside', 'enable' }}
    def bf_cfg(site, *keys)
      Butterfly.cfg(site, *keys)
    end

    # Translation (Hexo _p): {{ site | t: 'post.created' }} or with args
    def t(site, key, *args)
      Butterfly.t(site, key, *args)
    end

    # --- Dates -----------------------------------------------------------------
    def bf_date_xml(time)
      Butterfly.date_xml(to_time(time))
    end

    def bf_date(time, site)
      Butterfly.date_format(to_time(time), Butterfly.resolve_site(site).config['date_format'] || '%Y-%m-%d')
    end

    def bf_date_custom(time, fmt)
      Butterfly.date_format(to_time(time), fmt)
    end

    def bf_full_date(time, site)
      Butterfly.full_date(to_time(time), site)
    end

    def bf_runtime_date(str)
      t = Butterfly.parse_runtime_date(str)
      t ? Butterfly.date_xml(t) : ''
    end

    def to_time(v)
      return nil if v.nil?
      return v if v.is_a?(Time)
      return v.to_time if v.respond_to?(:to_time)
      Time.parse(v.to_s)
    rescue StandardError
      nil
    end

    # --- Content helpers -------------------------------------------------------
    def bf_wordcount(content)
      Butterfly.wordcount(content)
    end

    def bf_min2read(content)
      Butterfly.min2read(content)
    end

    def bf_totalcount(posts)
      Butterfly.totalcount(posts)
    end

    def bf_post_desc(post, site)
      Butterfly.post_desc(post, site)
    end

    def bf_strip_html(html)
      Butterfly.strip_html(html)
    end

    def bf_truncate(str, length)
      Butterfly.truncate(str, length.to_i)
    end

    def bf_bg_path(site, path)
      Butterfly.get_bg_path(site, path)
    end

    def bf_image?(value)
      Butterfly.image?(value) ? 'img' : nil
    end

    def bf_escape(str)
      Butterfly.escape_html(str)
    end

    def bf_json(obj)
      Butterfly.safe_json(obj)
    end

    # nil/empty -> "{}"; avoids `default: '{}'` which Liquid mis-parses ("}}").
    def bf_json_obj(obj)
      Butterfly.safe_json(obj.nil? || obj == '' ? {} : obj)
    end

    # url_for + encodeURL: {{ post.url | bf_url: site }}
    def bf_url(path, site = nil)
      Butterfly.encode_url(Butterfly.url_for(site, path.to_s))
    end

    def bf_tag_url(site, tag)
      # tag_url already percent-encodes the tag name; url_for adds the site root.
      Butterfly.url_for(site, Butterfly.tag_url(site, tag))
    end

    def bf_cat_url(site, path)
      Butterfly.url_for(site, Butterfly.category_url(site, Array(path)))
    end

    def bf_archive_url(site, year = nil, month = nil)
      Butterfly.archive_url(site, year, month)
    end

    # Menu value "link || icon" / "link || title || color" splitter
    def bf_split(value, n = nil)
      parts = value.to_s.split('||').map(&:strip)
      n ? parts[n.to_i] : parts
    end

    # Is the link external (http/https)?
    def bf_external?(url)
      %r{\Ahttps?://}i.match?(url.to_s) || url.to_s.start_with?('mailto:')
    end

    # --- TOC (Hexo `toc()` helper) --------------------------------------------
    def bf_toc(html, list_number = true)
      Butterfly.toc_html(html.to_s, list_number)
    end

    def bf_has_toc?(html)
      !Butterfly.toc_items(html.to_s).empty?
    end

    # --- Markdown --------------------------------------------------------------
    def bf_render_md(text, site)
      converter = Butterfly.resolve_site(site).find_converter_instance(Jekyll::Converters::Markdown)
      converter.convert(text.to_s)
    end

    # --- Related posts (scripts/helpers/related_post.js) ----------------------
    # Deterministic ordering: weight desc, then date desc (Hexo uses random).
    def bf_related_posts(post, site)
      Butterfly.related_posts_html(post, site)
    end

    # --- Aside widgets rendered in Ruby to match Hexo helpers byte-for-byte ---
    def bf_aside_archives(site)
      Butterfly.aside_archives_html(site)
    end

    def bf_aside_categories(site)
      Butterfly.aside_categories_html(site)
    end

    def bf_tag_cloud(site, page = 'index')
      Butterfly.tag_cloud_html(site, page)
    end

    def bf_list_categories(site)
      Butterfly.list_categories_html(site)
    end

    def bf_tag_cloud_page(site, orderby = 'random', min = 1.2, max = 1.5, unit = 'em')
      Butterfly.cloud_tags_html(site, orderby, min, max, unit)
    end

    def bf_categories_for(post)
      Array(post['categories']).map { |c| c }
    end

    def bf_cat_path(post, idx)
      Array(post['categories'])[0..idx.to_i]
    end

    def bf_posts_for_tag(site, tag)
      Butterfly.sorted_posts(Butterfly.posts_for_tag(site, tag))
    end

    def bf_posts_for_cat(site, path)
      Butterfly.sorted_posts(Butterfly.posts_for_category(site, Array(path)))
    end

    def bf_sorted(posts)
      Butterfly.sorted_posts(posts)
    end

    def bf_archive_groups(posts)
      groups = Hash.new { |h, k| h[k] = [] }
      Butterfly.sorted_posts(posts).each { |p| groups[p.date.year] << p }
      groups.sort_by { |y, _| -y }.map { |y, list| [y, list] }
    end

    def bf_month_groups(posts)
      groups = Hash.new { |h, k| h[k] = [] }
      Butterfly.sorted_posts(posts).each { |p| groups[[p.date.year, p.date.month]] << p }
      groups.sort_by { |k, _| [-k[0], -k[1]] }.map { |k, list| [k[0], k[1], list] }
    end

    def bf_archive_name(site, year, month = nil)
      Butterfly.archive_name(site, year, month)
    end

    def bf_year_label(year)
      "#{year}"
    end

    # Sticky (pin) support
    def bf_sticky?(post)
      s = post['sticky']
      !s.nil? && s.to_i.positive? || post['top'] == true
    end

    # Page type for `GLOBAL_CONFIG_SITE.pageType` and body class
    def bf_page_type(page)
      page['page_type'] || 'page'
    end

    # Find archive page title like Hexo's findArchivesTitle
    def bf_archive_title(site, page)
      Butterfly.archive_title(site, page)
    end

    def bf_asset(site, key)
      cfg = Butterfly.cfg(site, 'asset') || {}
      path = cfg[key.to_s] || Butterfly.default_config['asset'][key.to_s]
      return nil if path.nil? || path.to_s.empty?
      v = Butterfly.cfg(site, 'theme_version')
      url = Butterfly.url_for(site, path)
      Butterfly.cfg(site, 'CDN', 'version') == false ? url : "#{url}?v=#{v}"
    end

    # Third-party CDN URL like Hexo's `theme.asset.*` (unpkg / cdnjs / custom)
    def bf_cdn(site, name, version, path)
      Butterfly.cdn_url(site, name, version, path)
    end

    def bf_fontawesome(site)
      Butterfly.fontawesome_url(site)
    end

    def bf_version(site)
      Butterfly.cfg(site, 'theme_version')
    end

    def bf_newer(a, b)
      return a if b.nil?
      return b if a.nil?
      a.date > b.date ? a : b
    end

    def bf_in(arr, item)
      arr.respond_to?(:include?) && arr.include?(item)
    end

    def bf_where_tag(posts, tag)
      Butterfly.sorted_posts(posts.select { |p| Array(p['tags']).include?(tag) })
    end

    def bf_sample(arr, n)
      arr.first(n.to_i)
    end

    def bf_plus(a, b)
      a.to_i + b.to_i
    end

    def bf_mod(a, b)
      a.to_i % b.to_i
    end

    def bf_abs(n)
      n.to_i.abs
    end

    def bf_jekyll_version(_site)
      Jekyll::VERSION
    end

    def bf_md5(str)
      require 'digest'
      Digest::MD5.hexdigest(str.to_s)
    end

    # Hexo counts nested categories as separate nodes (A and A/B)
    def bf_categories_count(site)
      Butterfly.category_tree(site)[:all].size
    end

    # Render "## text" through Markdown and inject the Butterfly headerlink
    def bf_heading(site, text, level = 2)
      html = bf_render_md("#{'#' * level.to_i} #{text}", site)
      Butterfly.process_headerlinks(html)
    end

    def bf_toc_number(page, site)
      page['toc_number'].nil? ? Butterfly.cfg(site, 'toc', 'number') : page['toc_number']
    end

    def bf_toc_expand(page, site)
      page['toc_expand'].nil? ? Butterfly.cfg(site, 'toc', 'expand') : page['toc_expand']
    end

    def bf_toc_style_simple(page, site)
      page['toc_style_simple'].nil? ? Butterfly.cfg(site, 'toc', 'style_simple') : page['toc_style_simple']
    end

    def bf_now_xml(_site)
      Butterfly.date_xml(Time.now)
    end

    # Liquid 4 lacks `is string`; expose the kind of a config value instead.
    def bf_kind(value)
      case value
      when Hash then 'hash'
      when Array then 'array'
      when String then 'string'
      when NilClass then 'nil'
      when TrueClass, FalseClass then 'boolean'
      else 'other'
      end
    end

    # Posts sharing the same `series` front matter (aside card_post_series)
    def bf_series_posts(site, name)
      posts = Butterfly.resolve_site(site).posts.docs.select { |p| p.data['series'] == name }
      Butterfly.sorted_posts(posts).reverse
    end

    def bf_group_series(site)
      groups = Hash.new { |h, k| h[k] = [] }
      Butterfly.resolve_site(site).posts.docs.each { |p| groups[p.data['series']] << p if p.data['series'] }
      groups.transform_values { |v| Butterfly.sorted_posts(v).reverse }
    end
  end
end

Liquid::Template.register_filter(Jekyll::ButterflyFilters)