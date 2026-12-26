# =============================================================================
# Butterfly for Jekyll — Markdown post-processing
# Makes kramdown's output match Hexo's marked renderer:
#   * headings get the Butterfly `<a class="headerlink">` anchor
#   * anchor ids follow Hexo's slugize (case preserved, CJK kept)
#   * code blocks become Hexo's `figure.highlight` + gutter/code table with
#     highlight.js class names (Rouge tokens are mapped)
#   * external links get target="_blank" rel="noopener" (Hexo external_link)
# =============================================================================
require 'cgi'
require 'rouge'

# --- Anchor ids: Hexo `slugize(stripHTML(text).trim(), {transform: 0})` -------
# kramdown is lazily loaded by Jekyll, so pull in its definition before overriding.
require 'kramdown/utils/html'

module Kramdown
  module Utils
    module Html
      class << self
        def generate_id(str)
          s = str.to_s
          # strip diacritics (approximation of hexo-util escape_diacritic)
          s = s.unicode_normalize(:nfd).gsub(/\p{Mn}/, '')
          s = s.gsub(/[\u0000-\u001f]/, '')
          s = s.gsub(/[\s~`!@#$%^&*()\-_+=\[\]{}|\\;:"'<>,.?\/]+/, '-')
          s = s.gsub(/-{2,}/, '-').gsub(/\A-+|-+\z/, '')
          s
        end
      end
    end
  end
end

module Butterfly
  module_function

  HL_CLASS_MAP = {
    Keyword: 'keyword', 'Name::Function' => 'title function_', 'Name::Builtin' => 'built_in',
    'Name::Builtin::Pseudo' => 'variable language_', 'Literal::String' => 'string',
    'Literal::String::Double' => 'string', 'Literal::String::Single' => 'string',
    'Literal::String::Backtick' => 'string', 'Literal::String::Char' => 'string',
    'Literal::String::Heredoc' => 'string', 'Literal::String::Interpol' => 'string',
    'Literal::String::Escape' => 'string', 'Literal::String::Regex' => 'regexp',
    'Literal::String::Symbol' => 'symbol', 'Literal::Number' => 'number',
    'Literal::Number::Integer' => 'number', 'Literal::Number::Float' => 'number',
    'Literal::Number::Hex' => 'number', 'Comment' => 'comment', 'Comment::Single' => 'comment',
    'Comment::Multiline' => 'comment', 'Comment::Preproc' => 'meta', 'Comment::Special' => 'comment',
    'Comment::Doc' => 'comment', 'Name::Variable' => 'variable', 'Name::Constant' => 'literal',
    'Name::Class' => 'title class_', 'Name::Namespace' => 'title class_',
    'Name::Decorator' => 'meta', 'Name::Attribute' => 'attr', 'Name::Tag' => 'tag',
    'Name::Label' => 'symbol', 'Generic::Heading' => 'section', 'Generic::Emph' => 'emphasis',
    'Generic::Strong' => 'strong', 'Generic::Deleted' => 'deletion', 'Generic::Inserted' => 'addition',
    'Punctuation::Indicator' => 'meta', 'Operator::Word' => 'keyword'
  }.freeze

  LANG_ALIASES = {
    'sh' => 'bash', 'shell' => 'bash', 'zsh' => 'bash', 'yml' => 'yaml',
    'md' => 'markdown', 'html' => 'xml', 'svg' => 'xml', 'plaintext' => 'text', 'text' => 'text'
  }.freeze

  # --- Code blocks ------------------------------------------------------------
  # Rouge token -> highlight.js class name
  def hl_class_for(token)
    HL_CLASS_MAP[token.to_s] || (token.to_s.start_with?('Literal::String') ? 'string' : nil)
  end

  def rouge_lang(lang)
    return nil if lang.nil? || lang.empty?
    l = LANG_ALIASES.fetch(lang.downcase, lang.downcase)
    Rouge::Lexer.find(l) ? l : nil
  end

  # highlight.js' escapeHTML: & < > " ' { }  (matches Hexo's figure output byte-for-byte)
  def hl_escape(value)
    value.to_s.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;')
          .gsub('"', '&quot;').gsub("'", '&#x27;').gsub('{', '&#123;').gsub('}', '&#125;')
  end

  # Render one line of highlighted code (tokens already split by line)
  def hl_line(tokens)
    tokens.map do |tok, val|
      cls = hl_class_for(tok)
      esc = hl_escape(val)
      cls ? "<span class=\"#{cls}\">#{esc}</span>" : esc
    end.join
  end

  # Hexo `figure.highlight` output with line numbers (highlight.js style).
  def render_figure(code, lang)
    lexer_lang = rouge_lang(lang)
    display_lang = lang.nil? || lang.empty? ? 'plaintext' : lang.downcase
    plain = lexer_lang.nil?
    lines = if plain
              code.sub(/\n\z/, '').split("\n", -1)
            else
              highlighted_lines(code, lexer_lang)
            end
    gutter = lines.each_index.map { |i| "<span class=\"line\">#{i + 1}</span>" }.join('<br>') + '<br>'
    body = lines.map { |l| "<span class=\"line\">#{l}</span>" }.join('<br>')
    body += '<br><span class="line"></span><br>' unless plain
    <<~HTML
      <figure class="highlight #{display_lang}"><table><tr><td class="gutter"><pre>#{gutter}</pre></td><td class="code"><pre>#{body}</pre></td></tr></table></figure>
    HTML
  end

  def highlighted_lines(code, lexer_lang)
    lexer = Rouge::Lexer.find(lexer_lang)
    tokens = lexer.lex(code.sub(/\n\z/, ''))
    lines = [[]]
    tokens.each do |tok, val|
      first = true
      val.split("\n", -1).each do |part|
        lines << [] unless first
        first = false
        lines.last << [tok, part] unless part.empty?
      end
    end
    lines.map { |l| hl_line(l) }
  end

  # rubocop:disable Layout/LineLength — regex literals cannot be split across lines
  KRAMDOWN_BLOCK_RE = %r{<div class="language-([\w+-]*)\s*highlighter-rouge"><div class="highlight"><pre class="highlight"><code>(.*?)</code></pre></div></div>}mi
  KRAMDOWN_PLAIN_BLOCK_RE = %r{<div class="highlighter-rouge"><div class="highlight"><pre class="highlight"><code>(.*?)</code></pre></div></div>}mi
  KRAMDOWN_INLINE_CODE_RE = %r{<code class="language-[\w+-]*\s*highlighter-rouge">(.*?)</code>}mi
  # rubocop:enable Layout/LineLength

  def process_code_blocks(html)
    html = html.gsub(KRAMDOWN_BLOCK_RE) do
      render_figure(CGI.unescapeHTML(strip_tags(Regexp.last_match(2))), Regexp.last_match(1))
    end
    html = html.gsub(KRAMDOWN_PLAIN_BLOCK_RE) do
      render_figure(CGI.unescapeHTML(strip_tags(Regexp.last_match(1))), nil)
    end
    html.gsub(KRAMDOWN_INLINE_CODE_RE) { "<code>#{hl_escape(CGI.unescapeHTML(strip_tags(Regexp.last_match(1))))}</code>" }
  end

  def strip_tags(s)
    s.gsub(%r{<[^>]+>}, '')
  end

  # --- Liquid syntax inside code (Hexo leaves it untouched) -------------------
  # Liquid runs before Markdown in Jekyll, so `{% note %}` or `{{ x }}` written
  # *inside* inline code / fenced blocks would be parsed as template code. Swap
  # them for private-use placeholders before rendering and restore afterwards.
  LIQ_OPEN_TAG = "\uE000".freeze
  LIQ_CLOSE_TAG = "\uE001".freeze
  LIQ_OPEN_VAR = "\uE002".freeze
  LIQ_CLOSE_VAR = "\uE003".freeze
  FENCED_RE = /```[^\n]*\n.*?```/m.freeze
  INLINE_CODE_RE = /(`+)[^\n]*?\1/.freeze

  def protect_liquid_in_code(markdown)
    protect = lambda do |snippet|
      snippet.gsub('{%', LIQ_OPEN_TAG).gsub('%}', LIQ_CLOSE_TAG)
             .gsub('{{', LIQ_OPEN_VAR).gsub('}}', LIQ_CLOSE_VAR)
    end
    markdown.gsub(FENCED_RE) { |m| protect.call(m) }
            .gsub(INLINE_CODE_RE) { |m| protect.call(m) }
  end

  def restore_liquid_in_code(html)
    html.gsub(LIQ_OPEN_TAG, '&#123;%').gsub(LIQ_CLOSE_TAG, '%&#125;')
       .gsub(LIQ_OPEN_VAR, '&#123;&#123;').gsub(LIQ_CLOSE_VAR, '&#125;&#125;')
  end

  # --- Headings: inject Butterfly headerlink ---------------------------------
  # Only inside post/page *content* (Hexo's marked renderer does the same);
  # template headings such as #site-title must stay untouched.
  HEADING_TAG_RE = %r{<h([1-6])([^>]*?)\s+id="([^"]*)"([^>]*)>}m

  def process_headerlinks(html)
    html.gsub(HEADING_TAG_RE) do |whole|
      # Capture groups first: a `=~` here would clobber Regexp.last_match.
      level = Regexp.last_match(1)
      pre = Regexp.last_match(2)
      id = Regexp.last_match(3)
      post = Regexp.last_match(4)
      # idempotent: never add a second anchor to the same heading
      next whole if whole.include?('class="headerlink"')
      title = CGI.escapeHTML(CGI.unescapeHTML(id))
      "<h#{level}#{pre} id=\"#{id}\"#{post}>"         "<a href=\"##{id}\" class=\"headerlink\" title=\"#{title}\"></a>"
    end
  end

  # --- External links (Hexo `external_link` filter) --------------------------
  ANCHOR_RE = %r{<a\b([^>]*)>}i

  def process_external_links(html, site)
    site_url = site.config['url'].to_s.sub(%r{/\z}, '')
    html.gsub(ANCHOR_RE) do
      m = Regexp.last_match(0)
      attrs = Regexp.last_match(1)
      href = attrs[/\shref="([^"]*)"/, 1] || attrs[/\shref='([^']*)'/, 1]
      if href.nil? || attrs =~ /\starget=/i
        m
      elsif %r{\Ahttps?://}i.match?(href) && !href.start_with?(site_url)
        m.sub(/\shref=/, ' target="_blank" rel="noopener" href=')
      else
        m
      end
    end
  end

  # Markdown -> HTML, before the layout is applied (Hexo: marked + tag plugins)
  def process_content(content)
    html = process_code_blocks(content)
    html = process_headerlinks(html)
    restore_liquid_in_code(html)
  end

  # Full page, after the layout is applied (Hexo: after_render external_link)
  def process_page(html, site)
    html = process_external_links(html, site)
    restore_liquid_in_code(html)
  end
end

Jekyll::Hooks.register [:pages, :documents], :pre_render do |doc|
  doc.content = Butterfly.protect_liquid_in_code(doc.content) if doc.content.is_a?(String)
end

Jekyll::Hooks.register [:pages, :documents], :post_convert do |doc|
  doc.content = Butterfly.process_content(doc.content) if doc.content.is_a?(String) && !doc.content.empty?
end

Jekyll::Hooks.register [:pages, :documents], :post_render do |doc|
  doc.output = Butterfly.process_page(doc.output, doc.site) if doc.output.is_a?(String) && !doc.output.empty?
end