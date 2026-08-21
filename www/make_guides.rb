#!/usr/bin/env ruby
# Generates the guides: copies of the rdoc pages for the README and the .rdoc files in
# doc, carrying the website's header and stylesheets in place of rdoc's.

require 'fileutils'
require 'pathname'
require 'set'

ROOT = File.expand_path('..', File.dirname(File.absolute_path(__FILE__)))
RDOC_FILE_DIR = 'rdoc/files'
STYLESHEETS = %w'/css/application.css /css/rdoc.css'.freeze

def sources
  ['README.rdoc', *Dir.glob('doc/*.rdoc', base: ROOT).sort]
end



# The relative urls a website page links to.
def linked_urls(website_page)
  File.read(website_page).scan(/(?:href|src)="([^"#]+)/).flatten.uniq.reject do |url|
    url.start_with?('/', '..') || url =~ %r{\A[a-z][a-z0-9+.-]*:}i
  end
end

# Warn about anything the website links to that does not exist, so that a page rdoc
# did not generate under the name the website expects does not go unnoticed.
def check_links(pages)
  pages.flat_map{|page| linked_urls(page)}.uniq.sort.each do |url|
    warn "Warning: #{url} is linked from the website but does not exist" unless File.exist?(url)
  end
end

def guide_url(url, rdoc_dir, rdoc_pages)
  return url if url.empty? || url.start_with?('#', '/') || url =~ /\A[a-z][a-z0-9+.-]*:/i

  path, fragment = url.split('#', 2)
  return url if path.nil? || path.empty?

  target = (rdoc_dir + path).cleanpath
  return url if rdoc_pages.include?(target.to_s)

  fragment ? "/#{target}##{fragment}" : "/#{target}"
end

def site_header
  @site_header ||= File.read(File.join(ROOT, 'www/header.html'))
end

def replace_site_header(html)
  html = html.sub(/<body[^>]*>\n?/) do |body|
    "#{body}#{site_header}<main class='main'>\n<div class='main__container'>\n"
  end

  html = html.sub(%r{<div class='header'>.*?(?=<div id='content'>)}m, '')

  close = "</div>\n</main>\n"
  if html.include?("<div id='footer'>")
    html.sub("<div id='footer'>", "#{close}<div id='footer'>")
  else
    html.sub('</body>', "#{close}</body>")
  end
end

def make_guide(html, rdoc_page, rdoc_pages)
  rdoc_dir = Pathname.new(rdoc_page).dirname

  html = html.gsub(/\b(href|src)=('|")([^'"]*)\2/) do
    "#{$1}=#{$2}#{guide_url($3, rdoc_dir, rdoc_pages)}#{$2}"
  end

  # Replace rdoc stylesheet with the website's
  html = html.sub(%r{<link[^>]+href=('|")[^'"]*css/style\.css\1[^>]*>}) do
    STYLESHEETS.map do |stylesheet|
      "<link href='#{stylesheet}' media='screen' rel='stylesheet' type='text/css'>"
    end.join("\n")
  end

  # application.css styles the page through these classes.
  html = html.sub(/<html\b/, "<html class='html'")
  html = html.sub(/<body class='([^']*)'/){"<body class='#{$1} body'"}

  replace_site_header(html)
end

Dir.chdir(File.join(ROOT, 'www/public'))

pages = Dir['../pages/*.html.erb'].map{|page| File.basename(page, '.erb')}.select{|page| File.file?(page)}
abort "No website pages in www/public, run www/make_www.rb first" if pages.empty?
abort "www/public/#{RDOC_FILE_DIR} does not exist, run rake website_rdoc first" unless File.directory?(RDOC_FILE_DIR)

guides = sources.to_h do |source|
  guide = source.sub(/\.rdoc\z/, '_rdoc.html')
  rdoc_page = File.join(RDOC_FILE_DIR, guide)
  abort "#{rdoc_page} does not exist, so rdoc did not generate a page for #{source}" unless File.file?(rdoc_page)
  [guide, rdoc_page]
end

rdoc_pages = Set.new(guides.values)

FileUtils.rm_rf(guides.keys.map{|guide| guide.split('/').first}.uniq)

guides.each do |guide, rdoc_page|
  FileUtils.mkdir_p(File.dirname(guide))
  File.open(guide, 'wb'){|f| f.write(make_guide(File.read(rdoc_page), rdoc_page, rdoc_pages))}
end

puts "Generated #{guides.length} guides"
check_links(pages)
