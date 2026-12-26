# =============================================================================
# Butterfly for Jekyll — HTML-rendering helpers
# Ruby ports of Hexo helpers whose raw HTML output is embedded via `!=` in Pug:
# toc, related_posts, aside_archives, aside_categories, tagcloud/cloudTags,
# list_categories. Whitespace is kept close to the originals.
# =============================================================================
require 'cgi'

module Butterfly
  module_function

  # --- TOC (hexo toc helper + hexo-util tocObj) -------------------------------
  HEADING_RE = /<h([1-6])([^>]*)>(.*?)<\/h\1>/mi
  NON_WORD_RE = %r{\A\s*[^a-zA-Z0-9]\s*\z}
  TAG_RE = %r{<[^>]+>}

  def toc_items(html)
    html.to_s.scan(HEADING_RE).map do |level, attrs, inner|
      id = attrs[/\sid="([^"]*)"/, 1]
      text = inner.gsub(%r{<a\b[^>]*>.*?</a>}mi) do |m|
        plain = m.gsub(TAG_RE, '')
        plain =~ NON_WORD_RE ? '' : plain
      end
      text = text.gsub(TAG_RE, '')
      unnumbered = attrs.include?('data-toc-unnumbered="true"')
      { level: level.to_i, id: id, text: CGI.escapeHTML(text), unnumbered: unnumbered }
    end
  end

  def toc_html(html, list_number = true)
    data = toc_items(html)
    return '' if data.empty?
    result = +'<ol class="toc">'
    last_number = [0] * 6
    first_level = 0
    last_level = 0
    data.each do |el|
      level = el[:level]
      last_number[level - 1] += 1 unless el[:unnumbered]
      (level...6).each { |i| last_number[i] = 0 }
      if first_level != 0
        (level...last_level).each { result << '</li></ol>' }
        result << (level > last_level ? '<ol class="toc-child">' : '</li>')
      else
        first_level = level
      end
      result << "<li class=\"toc-item toc-level-#{level}\">"
      result << if el[:id]
                  "<a class=\"toc-link\" href=\"##{encode_segment(el[:id])}\">"
                else
                  '<a class="toc-link">'
                end
      if list_number && !el[:unnumbered]
        result << '<span class="toc-number">'
        (first_level - 1...level).each { |i| result << "#{last_number[i]}." }
        result << '</span> '
      end
      result << "<span class=\"toc-text\">#{el[:text]}</span></a>"
      last_level = level
    end
    (first_level - 1...last_level).each { result << '</li></ol>' }
    result
  end

  # --- Related posts (scripts/helpers/related_post.js) -----------------------
  # `url` may be "/a/", "/a/index.html" or a Drop value; compare on a canonical form.
  def normalize_url(u)
    strip_index(u.to_s.sub(%r{\.html\z}, '/'))
  end

  def related_posts_html(post, site)
    tags = Array(field(post, 'tags'))
    return '' if tags.empty?
    self_url = normalize_url(field(post, 'url'))
    related = {}
    tags.each do |tag|
      posts_for_tag(site, tag).each do |p|
        key = normalize_url(field(p, 'url'))
        next if key == self_url
        if related[key]
          related[key][:weight] += 1
        else
          related[key] = { post: p, weight: 1 }
        end
      end
    end
    return '' if related.empty?
    limit = cfg(site, 'related_post', 'limit') || 6
    date_type = cfg(site, 'related_post', 'date_type') || 'created'
    headline = t(site, 'post.recommend')
    list = related.values.sort_by { |r| [-r[:weight], -r[:post].date.to_i] }
    date_fmt = resolve_site(site).config['date_format'] || '%Y-%m-%d'
    out = +'<div class="relatedPosts">'
    out << "<div class=\"headline\"><i class=\"fas fa-thumbs-up fa-fw\"></i>" \
           "<span>#{headline}</span></div>"
    out << '<div class="relatedPosts-list">'
    list.first(limit).each do |r|
      p = r[:post]
      cover = p['cover'] || 'var(--default-bg-color)'
      title = escape_html(p['title'])
      desc = post_desc(p, site)
      klass = desc ? 'pagination-related' : 'pagination-related no-desc'
      out << "<a class=\"#{klass}\" href=\"#{url_for(site, post_url(p))}\" title=\"#{title}\">"
      if p['cover_type'] == 'img'
        out << "<img class=\"cover\" src=\"#{url_for(site, cover)}\" alt=\"cover\">"
      else
        out << "<div class=\"cover\" style=\"background: #{cover}\"></div>"
      end
      if date_type == 'created'
        icon = 'far fa-calendar-alt'
        d = p.date
      else
        icon = 'fas fa-history'
        d = p['updated_time'] || p.date
      end
      out << '<div class="info text-center"><div class="info-1"><div class="info-item-1">' \
             "<i class=\"#{icon} fa-fw\"></i> #{date_format(d, date_fmt)}</div>"
      out << "<div class=\"info-item-2\">#{title}</div></div>"
      out << "<div class=\"info-2\"><div class=\"info-item-1\">#{desc}</div></div>" if desc
      out << '</div></a>'
    end
    out << '</div></div>'
    out
  end

  # --- Aside: archives (scripts/helpers/aside_archives.js) -------------------
  MONTHS_EN = %w[January February March April May June July August September October November December]

  def archive_name(site, year, month = nil)
    fmt = month ? (cfg(site, 'aside', 'card_archives', 'format') || 'MMMM YYYY') : 'YYYY'
    moment_format(fmt, year, month)
  end

  def moment_format(fmt, year, month = nil)
    fmt.to_s.gsub(/YYYY|MMMM|MMM|MM|M/) do |tok|
      case tok
      when 'YYYY' then year.to_s
      when 'MMMM' then MONTHS_EN[month - 1]
      when 'MMM' then MONTHS_EN[month - 1][0, 3]
      when 'MM' then format('%02d', month)
      else month.to_s
      end
    end
  end

  def archive_groups_monthly(site)
    groups = Hash.new { |h, k| h[k] = [] }
    resolve_site(site).posts.docs.each { |p| groups[[p.date.year, p.date.month]] << p }
    groups.sort_by { |k, _| [k[0], k[1]] }
  end

  def aside_archives_html(site)
    type = cfg(site, 'aside', 'card_archives', 'type') || 'monthly'
    order = cfg(site, 'aside', 'card_archives', 'order') || -1
    limit = cfg(site, 'aside', 'card_archives', 'limit')
    # Build ascending, then apply `order` (-1 = newest first, like Hexo)
    groups = if type == 'yearly'
               resolve_site(site).posts.docs.group_by { |p| [p.date.year] }.sort_by { |k, _| k[0] }
             else
               archive_groups_monthly(site)
             end
    groups = groups.reverse if order == -1
    data = groups.map { |k, list| { year: k[0], month: k[1], count: list.length } }
    limited = limit.to_i.positive? ? data.first(limit) : data
    more = ''
    if data.length > limited.length
      more = "<a class=\"card-more-btn\" href=\"#{url_for(site, archive_url(site))}\" " \
             "title=\"#{t(site, 'aside.more_button')}\"><i class=\"fas fa-angle-right\"></i></a>"
    end
    header = '<div class="item-headline"><i class="fas fa-archive"></i>' \
             "<span>#{t(site, 'aside.card_archives')}</span>#{more}</div>"
    list = "<ul class=\"card-archive-list\">#{limited.map { |item| archive_list_item(site, item, type) }.join('')}</ul>"
    header + list
  end

  def archive_list_item(site, item, type)
    url = url_for(site, archive_url(site, item[:year], type == 'monthly' ? item[:month] : nil))
    <<~HTML.strip
      <li class="card-archive-list-item">
          <a class="card-archive-list-link" href="#{url}">
            <span class="card-archive-list-date">
              #{archive_name(site, item[:year], item[:month])}
            </span>
            <span class="card-archive-list-count">#{item[:count]}</span>
          </a>
        </li>

    HTML
  end

  # --- Aside: categories (scripts/helpers/aside_categories.js) ---------------
  def aside_categories_html(site)
    roots = category_tree(site)[:roots]
    return '' if roots.empty?
    all = category_tree(site)[:all].values
    limit_cfg = cfg(site, 'aside', 'card_categories', 'limit')
    limit = limit_cfg.to_i.zero? ? all.length : (limit_cfg || all.length)
    expand = cfg(site, 'aside', 'card_categories', 'expand') || 'none'
    is_expand = expand != 'none'
    expand_class = is_expand && expand == true ? 'expand' : ''
    more = category_more_button(site, all.length > limit)
    out = +''
    # Each recursion level renders into its own buffer; `out` only receives the top level.
    render_cat = lambda do |nodes, level, parent_is_root, remaining|
      local = +''
      nodes.each do |cat|
        break if remaining <= 0
        remaining -= 1
        child = ''
        if cat.children.any?
          rendered, remaining = render_cat.call(cat.children, level + 1, false, remaining)
          child = rendered
        end
        parent_class = is_expand && parent_is_root && !child.empty? ? 'parent' : ''
        local << "<li class=\"card-category-list-item #{parent_class}\">"
        local << "<a class=\"card-category-list-link\" href=\"#{url_for(site, category_url(site, cat.path))}\">"
        local << "<span class=\"card-category-list-name\">#{cat.name}</span>"
        local << "<span class=\"card-category-list-count\">#{cat.count}</span>"
        if is_expand && parent_is_root && !child.empty?
          local << "<i class=\"fas fa-caret-left #{expand_class}\"></i>"
        end
        local << '</a>'
        local << "<ul class=\"card-category-list child\">#{child}</ul>" unless child.empty?
        local << '</li>'
      end
      [local, remaining]
    end
    out, = render_cat.call(roots, 0, true, limit)
    list_class = is_expand && !out.empty? ? ' expandBtn' : ''
    '<div class="item-headline"><i class="fas fa-folder-open"></i>' \
      "<span>#{t(site, 'aside.card_categories')}</span>#{more}</div>\n" \
      "          <ul class=\"card-category-list#{list_class}\" id=\"aside-cat-list\">\n" \
      "            #{out}\n          </ul>"
  end

  def category_more_button(site, show)
    return '' unless show
    "<a class=\"card-more-btn\" href=\"#{url_for(site, category_url(site, []))}\" " \
      "title=\"#{t(site, 'aside.more_button')}\">\n      <i class=\"fas fa-angle-right\"></i></a>"
  end

  # --- Tag clouds -------------------------------------------------------------
  def tags_with_counts(site)
    counts = Hash.new(0)
    resolve_site(site).posts.docs.each { |p| Array(p.data['tags']).each { |tg| counts[tg] += 1 } }
    counts
  end

  # Hexo `tagcloud` helper (aside card)
  def tag_cloud_html(site, _page = 'index')
    counts = tags_with_counts(site)
    return '' if counts.empty?
    limit = cfg(site, 'aside', 'card_tags', 'limit')
    order = cfg(site, 'aside', 'card_tags', 'order') || 1
    color = cfg(site, 'aside', 'card_tags', 'color')
    tags = counts.sort_by { |n, _| n }
    tags = tags.reverse if order == -1
    tags = tags.first(limit) if limit.to_i.positive?
    return tag_cloud_plain(site, tags) unless color
    cloud_tags_html(site, 'name', 1.15, 1.45, 'em', tags)
  end

  def fmt_size(size)
    format('%.2f', size).sub(/\.?0+\z/, '')
  end

  def tag_cloud_plain(site, tags)
    min_font = 1.1
    max_font = 1.5
    sizes = tags.map { |_, c| c }.uniq.sort
    length = sizes.length - 1
    tags.map do |name, count|
      ratio = length != 0 ? sizes.index(count).to_f / length : 0
      size = min_font + ((max_font - min_font) * ratio)
      style = "font-size: #{fmt_size(size)}em;"
      style += " color: #{mix_color('#999', '#99a9bf', ratio)}"
      href = encode_url(url_for(site, tag_url(site, name)))
      "<a href=\"#{href}\" style=\"#{style}\">#{name}</a>"
    end.join("\n")
  end

  def hex_to_rgb(hex)
    h = hex.to_s.delete('#')
    h = h.chars.map { |c| c + c }.join if h.length == 3
    [h[0, 2].to_i(16), h[2, 2].to_i(16), h[4, 2].to_i(16)]
  end

  def mix_color(start_color, end_color, ratio)
    a = hex_to_rgb(start_color)
    b = hex_to_rgb(end_color)
    rgb = a.zip(b).map { |x, y| (x + (y - x) * ratio).round }
    hex = rgb.map { |v| format('%02x', v) }.join
    if rgb.all? { |v| v % 17 == 0 }
      hex = hex.chars.each_slice(2).map(&:first).join
    end
    "##{hex}"
  end

  # Hexo `cloudTags` helper (tags page)
  def cloud_tags_html(site, _orderby = 'random', min_font = 1.2, max_font = 1.5, unit = 'em', tags = nil)
    counts = tags_with_counts(site)
    return '' if counts.empty?
    tags ||= counts.to_a
    sizes = tags.map { |_, c| c }.uniq.sort
    length = sizes.length - 1
    tags.map do |name, count|
      ratio = length != 0 ? sizes.index(count).to_f / length : 0
      size = min_font + ((max_font - min_font) * ratio)
      color = "rgb(#{[rand(201), 50].max}, #{[rand(201), 50].max}, #{[rand(201), 50].max})"
      href = encode_url(url_for(site, tag_url(site, name)))
      "<a href=\"#{href}\" class=\"tag-cloud-item\" " \
        "style=\"font-size: #{fmt_size(size)}#{unit}; background-color: #{color};\">#{name}</a>"
    end.join('')
  end

  # Hexo `list_categories()` for the categories page:
  #   <li class="category-list-item"><a class="category-list-link">…</a>
  #     <span class="category-list-count">N</span><ul class="category-list-child">…</ul></li>
  def list_categories_html(site)
    roots = category_tree(site)[:roots]
    return '' if roots.empty?
    render = lambda do |nodes, child|
      items = nodes.map do |c|
        li = "<li class=\"category-list-item\">"              "<a class=\"category-list-link\" href=\"#{url_for(site, category_url(site, c.path))}\">#{c.name}</a>"              "<span class=\"category-list-count\">#{c.count}</span>"
        li += render.call(c.children, true) if c.children.any?
        "#{li}</li>"
      end
      "<ul class=\"#{child ? 'category-list-child' : 'category-list'}\">#{items.join('')}</ul>"
    end
    render.call(roots, false)
  end

  # --- Page titles ------------------------------------------------------------
  def archive_title(site, page)
    if page['archive_year']
      return archive_name(site, page['archive_year'], page['archive_month'])
    end
    default = t(site, 'page.archives')
    dir = resolve_site(site).config['archive_dir'] || 'archives'
    (cfg(site, 'menu') || {}).each do |k, v|
      return k if v.is_a?(String) && v.split('||').first.strip =~ %r{/#{Regexp.escape(dir)}/?\z}
    end
    default
  end

  # --- CDN URLs (theme.asset.*, events/cdn.js) -------------------------------
  def cdn_url(site, name, version, path)
    custom = cfg(site, 'CDN', 'option')
    if custom && custom[name] && !custom[name].to_s.empty?
      return custom[name]
    end
    provider = cfg(site, 'CDN', 'third_party_provider') || 'unpkg'
    use_version = cfg(site, 'CDN', 'version') != false
    v = use_version && version ? "@#{version}" : ''
    case provider
    when 'cdnjs'
      "https://cdnjs.cloudflare.com/ajax/libs/#{name}/#{version}/#{path.sub(%r{\Adist/}, '')}"
    when 'jsdelivr'
      "https://cdn.jsdelivr.net/npm/#{name}#{v}/#{path}"
    when 'local'
      "/js/lib/#{File.basename(path)}"
    else
      "https://unpkg.com/#{name}#{v}/#{path}"
    end
  end

  def fontawesome_url(site)
    custom = cfg(site, 'CDN', 'option')
    if custom && custom['fontawesome'] && !custom['fontawesome'].to_s.empty?
      return custom['fontawesome']
    end
    provider = cfg(site, 'CDN', 'third_party_provider') || 'unpkg'
    case provider
    when 'cdnjs' then 'https://cdnjs.cloudflare.com/ajax/libs/font-awesome/7.3.1/css/all.min.css'
    when 'local' then '/css/fontawesome/all.min.css'
    else 'https://unpkg.com/@fortawesome/fontawesome-free@7.3.1/css/all.min.css'
    end
  end
end