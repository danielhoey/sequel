#!/usr/bin/env ruby
# Creates copies of the rdoc pages linked from the website, styled to match the
# rest of the website.
#
# The pages rdoc generates for the files it documents all live in rdoc/files, and
# that directory is the top level of the website for the copies, so that the copy of
# rdoc/files/doc/security_rdoc.html is linked as doc/security_rdoc.html.  Every page
# under rdoc/files the website links to is copied, with rdoc's stylesheet replaced by
# the website's.  As only the linked pages are copied, links in the copies to pages
# that were not copied are pointed back at the original rdoc pages.
require 'fileutils'
require 'pathname'
require 'set'

# The rdoc pages the copies are made from.
RDOC_FILE_DIR = 'rdoc/files'

# Directories in public holding the website's own files, which are never copies.
WEBSITE_DIRS = %w'css images rdoc rdoc-adapters rdoc-plugins'.freeze

# Stylesheets the copies load instead of rdoc's.
STYLESHEETS = %w'application.css rdoc.css'.freeze

# Styled copy => rdoc page it is copied from, for every page the website links to.
def linked_pages(site_pages)
  pages = {}

  site_pages.each do |site_page|
    linked_urls(site_page).each do |url|
      next if website_files.include?(url.split('/').first)
      rdoc = File.join(RDOC_FILE_DIR, url)
      pages[url] = rdoc if File.file?(rdoc)
    end
  end

  pages
end

# The pages the website generates from www/pages.  A copy never replaces one of
# them, so that the copy of an rdoc index page cannot become the website's.
def website_pages
  @website_pages ||= Dir['../pages/*.html.erb'].map{|page| File.basename(page, '.erb')}
end

def website_files
  @website_files ||= (WEBSITE_DIRS + website_pages).to_set
end

# The relative urls a website page links to.
def linked_urls(site_page)
  File.read(site_page).scan(/(?:href|src)="([^"#]+)/).flatten.uniq.reject do |url|
    url.start_with?('/', '..') || url =~ %r{\A[a-z][a-z0-9+.-]*:}i
  end
end

# Warn about anything the website links to that does not exist, so that a page rdoc
# did not generate under the name the website expects does not go unnoticed.
def check_links(site_pages)
  site_pages.flat_map{|site_page| linked_urls(site_page)}.uniq.sort.each do |url|
    warn "Warning: #{url} is linked from the website but does not exist" unless File.exist?(url)
  end
end

# The url, which is relative to the rdoc page being copied, pointed back at the
# original rdoc pages unless it refers to a page that is also being copied.
def styled_url(url, rdoc_dir, styled_dir, rdoc_pages)
  return url if url.empty? || url.start_with?('#', '//') || url =~ /\A[a-z][a-z0-9+.-]*:/i

  path, fragment = url.split('#', 2)
  return url if path.nil? || path.empty?

  target = (rdoc_dir + path).cleanpath
  return url if rdoc_pages.include?(target.to_s)

  begin
    path = target.relative_path_from(styled_dir).to_s
  rescue ArgumentError
    return url
  end

  fragment ? "#{path}##{fragment}" : path
end

# The name of the file rdoc documents, as a page title.
def titled(name)
  name.sub(/\.rdoc\b/, '').tr('_', ' ').gsub(/\S+/){|word| word.sub(/\A[a-z]/, &:upcase)}
end

# The website's header, taken from the documentation page so that it stays in step
# with the layout the other pages are generated from.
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

# The page with the website's header and layout in place of rdoc's page header.
def style_header(html, prefix)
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

# The content of the rdoc page, styled to match the rest of the website.
def style_page(html, styled, rdoc, rdoc_pages)
  rdoc_dir = Pathname.new(rdoc).dirname
  styled_dir = Pathname.new(styled).dirname

  html = html.gsub(/\b(href|src)=('|")([^'"]*)\2/) do
    "#{$1}=#{$2}#{styled_url($3, rdoc_dir, styled_dir, rdoc_pages)}#{$2}"
  end

  # Load the website's stylesheets instead of rdoc's.
  prefix = '../' * styled.count('/')
  html = html.sub(%r{<link[^>]+href=('|")[^'"]*css/style\.css\1[^>]*>}) do
    STYLESHEETS.map do |stylesheet|
      "<link href='#{prefix}css/#{stylesheet}' media='screen' rel='stylesheet' type='text/css'>"
    end.join("\n")
  end

  # rdoc titles the page with the name of the file it documents.
  html = html.sub(%r{<title>(.*?)</title>}m){"<title>#{titled($1)}</title>"}

  # application.css styles the page through these classes.
  html = html.sub(/<html\b/, "<html class='html'")
  html = html.sub(/<body class='([^']*)'/){"<body class='#{$1} body'"}

  # Only pages with a method index leave room for it beside the documentation.
  if html.include?("id='method-list'")
    html = html.sub(/<div class='([^']*)' id='wrapper'/){"<div class='#{$1} has-method-list' id='wrapper'"}
  end

  # Use the website's header and layout in place of rdoc's page header.
  style_header(html, prefix)
end

Dir.chdir(File.join(File.dirname(__FILE__), 'public'))

site_pages = website_pages.select{|page| File.file?(page)}
abort "No website pages in www/public, run www/make_www.rb first" if site_pages.empty?
abort "www/public/#{RDOC_FILE_DIR} does not exist, run rake website_rdoc first" unless File.directory?(RDOC_FILE_DIR)

pages = linked_pages(site_pages)
rdoc_pages = Set.new(pages.values)

# Remove the copies from the previous run, so that pages the website no longer links
# to do not stay behind.  These are never the website's own files, as linked_pages
# skips those.
pages.each_key{|styled| FileUtils.rm_rf(styled.split('/').first)}

pages.each do |styled, rdoc|
  FileUtils.mkdir_p(File.dirname(styled))
  File.open(styled, 'wb'){|f| f.write(style_page(File.read(rdoc), styled, rdoc, rdoc_pages))}
end

puts "Styled #{pages.length} rdoc pages"
check_links(site_pages)
