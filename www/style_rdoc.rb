#!/usr/bin/env ruby
# Creates copies of the rdoc pages for the guides, styled to match the rest of the
# website.  Three kinds of file are involved: the guides, which are the .rdoc files
# the README and the files in doc; the rdoc pages, which are the HTML rdoc generates
# for them under rdoc/files; and the copies, which are the styled pages this script
# writes.
#
require 'fileutils'
require 'pathname'
require 'set'

ROOT = File.expand_path('..', File.dirname(File.absolute_path(__FILE__)))
RDOC_FILE_DIR = 'rdoc/files'
STYLESHEETS = %w'application.css rdoc.css'.freeze

def guides
  ['README.rdoc', *Dir.glob('doc/*.rdoc', base: ROOT).sort]
end

def page_for(guide)
  guide.sub(/\.rdoc\z/, '_rdoc.html')
end

# The pages the website generates from www/pages.
def website_pages
  @website_pages ||= Dir['../pages/*.html.erb'].map{|page| File.basename(page, '.erb')}
end

# The relative urls a website page links to.
def linked_urls(site_page)
  File.read(site_page).scan(/(?:href|src)="([^"#]+)/).flatten.uniq.reject do |url|
    url.start_with?('/', '..') || url =~ %r{\A[a-z][a-z0-9+.-]*:}i
  end
end

def check_links(site_pages)
  site_pages.flat_map{|site_page| linked_urls(site_page)}.uniq.sort.each do |url|
    warn "Warning: #{url} is linked from the website but does not exist" unless File.exist?(url)
  end
end

# The url, which is relative to the rdoc page being copied, pointed back at the original rdoc pages unless it refers to a page that is also being copied.
def copied_url(url, rdoc_dir, copy_dir, rdoc_pages)
  return url if url.empty? || url.start_with?('#', '//') || url =~ /\A[a-z][a-z0-9+.-]*:/i

  path, fragment = url.split('#', 2)
  return url if path.nil? || path.empty?

  target = (rdoc_dir + path).cleanpath
  return url if rdoc_pages.include?(target.to_s)

  begin
    path = target.relative_path_from(copy_dir).to_s
  rescue ArgumentError
    return url
  end

  fragment ? "#{path}##{fragment}" : path
end

def title(name)
  name.sub(/\.rdoc\b/, '').tr('_', ' ').gsub(/\S+/){|word| word.sub(/\A[a-z]/, &:upcase)}
end

# The website's header, taken from the documentation page
def site_header
  @site_header ||= begin
    header = File.read('documentation.html')[%r{<header class="header">.*?</header>}m]
    abort "www/public/documentation.html does not contain the website header" unless header
    header
  end
end

# The website's header, with its links pointing back up to the top of the website.
def site_header_at(prefix)
  # $~ is reset by the scheme check below, so the match is kept in locals.
  site_header.gsub(/\b(href|src)="([^"]*)"/) do
    attribute, url = $1, $2
    url = "#{prefix}#{url}" unless url.empty? || url.start_with?('#', '//') || url =~ /\A[a-z][a-z0-9+.-]*:/i
    %{#{attribute}="#{url}"}
  end
end

def replace_header(html, prefix)
  html = html.sub(/<body[^>]*>\n?/) do |body|
    "#{body}#{site_header_at(prefix)}\n<main class='main'>\n<div class='main__container'>\n"
  end

  html = html.sub(%r{<div class='header'>.*?(?=<div id='content'>)}m, '')

  close = "</div>\n</main>\n"
  if html.include?("<div id='footer'>")
    html.sub("<div id='footer'>", "#{close}<div id='footer'>")
  else
    html.sub('</body>', "#{close}</body>")
  end
end

# The content of an rdoc page, styled to match the rest of the website.
def style_page(html, copy, rdoc_page, rdoc_pages)
  rdoc_dir = Pathname.new(rdoc_page).dirname
  copy_dir = Pathname.new(copy).dirname

  html = html.gsub(/\b(href|src)=('|")([^'"]*)\2/) do
    "#{$1}=#{$2}#{copied_url($3, rdoc_dir, copy_dir, rdoc_pages)}#{$2}"
  end

  # Load the website's stylesheets instead of rdoc's.
  prefix = '../' * copy.count('/')
  html = html.sub(%r{<link[^>]+href=('|")[^'"]*css/style\.css\1[^>]*>}) do
    STYLESHEETS.map do |stylesheet|
      "<link href='#{prefix}css/#{stylesheet}' media='screen' rel='stylesheet' type='text/css'>"
    end.join("\n")
  end

  html = html.sub(%r{<title>(.*?)</title>}m){"<title>#{title($1)}</title>"}

  # application.css requires html and body classes
  html = html.sub(/<html\b/, "<html class='html'")
  html = html.sub(/<body class='([^']*)'/){"<body class='#{$1} body'"}

  # Use the website's header and layout in place of rdoc's page header.
  replace_header(html, prefix)
end

Dir.chdir(File.join(ROOT, 'www/public'))

site_pages = website_pages.select{|page| File.file?(page)}
abort "No website pages in www/public, run www/make_www.rb first" if site_pages.empty?
abort "www/public/#{RDOC_FILE_DIR} does not exist, run rake website_rdoc first" unless File.directory?(RDOC_FILE_DIR)

# Where each copy is written, and the rdoc page it is made from.
copies = guides.to_h do |guide|
  copy = page_for(guide)
  rdoc_page = File.join(RDOC_FILE_DIR, copy)
  abort "#{rdoc_page} does not exist, so rdoc did not generate a page for #{guide}" unless File.file?(rdoc_page)
  [copy, rdoc_page]
end

rdoc_pages = Set.new(copies.values)

# Remove the copies from the previous run, so that copies of guides that have been
# removed do not stay behind.  Every copy is README_rdoc.html or is in doc, so this
# never removes any of the website's own files.
FileUtils.rm_rf(copies.keys.map{|copy| copy.split('/').first}.uniq)

copies.each do |copy, rdoc_page|
  FileUtils.mkdir_p(File.dirname(copy))
  File.open(copy, 'wb'){|f| f.write(style_page(File.read(rdoc_page), copy, rdoc_page, rdoc_pages))}
end

puts "Styled #{copies.length} rdoc pages"
check_links(site_pages)
