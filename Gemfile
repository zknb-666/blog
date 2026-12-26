source "https://rubygems.org"

# Jekyll 4.x — Butterfly for Jekyll targets 4.4 (GitHub Pages compatible runtime).
# NOTE: jekyll 4.x pulls in native gems (sassc, eventmachine, http_parser.rb),
# so a C toolchain is required: run `ridk install` (RubyInstaller) once.
gem "jekyll", "~> 4.4"

group :jekyll_plugins do
  gem "jekyll-feed", "~> 0.12"
end

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo", "~> 2.0"
gem "tzinfo-data"

# Ruby 3.4+ no longer bundles these as default gems; Liquid requires bigdecimal
gem "bigdecimal"

# Rouge ships with Jekyll; pinned so the code-block port has a stable lexer set
gem "rouge", "~> 4.0"
