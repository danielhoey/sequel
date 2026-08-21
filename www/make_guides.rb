#!/usr/bin/env ruby
# Generates the guides: copies of the rdoc pages for the README and the .rdoc files in
# doc, carrying the website's header and stylesheets in place of rdoc's.
#
# A guide keeps the path rdoc gave its page, so that the guide made from
# rdoc/files/doc/security_rdoc.html is written to doc/security_rdoc.html and the links
# rdoc wrote between those pages still work.  Only these pages become guides, so a
# link in a guide to any other page rdoc generated is pointed back at the original
# rdoc page.
require 'fileutils'
require 'pathname'
require 'set'

# The top of the repository, so that the paths below do not depend on the directory
# the script is run from.
ROOT = File.expand_path('..', File.dirname(File.absolute_path(__FILE__)))

# The directory holding the rdoc pages the guides are made from.
RDOC_FILE_DIR = 'rdoc/files'

# Stylesheets a guide loads instead of rdoc's.
STYLESHEETS = %w'/css/application.css /css/rdoc.css'.freeze

# The files the guides are made from, relative to the top of the repository.  doc also
# holds the change log and the release notes, which are not guides and keep rdoc's own
# style.
def sources
  ['README.rdoc', *Dir.glob('doc/*.rdoc', base: ROOT).sort]
end

# The path of the guide made from a file, which is also the path of rdoc's page for it
# under RDOC_FILE_DIR.  rdoc names its page after the file, with the extension
# becoming part of the name, so doc/security.rdoc becomes doc/security_rdoc.html.
def guide_for(source)
  source.sub(/\.rdoc\z/, '_rdoc.html')
end

# The pages the website generates from www/pages.
def website_pages
  @website_pages ||= Dir['../pages/*.html.erb'].map{|page| File.basename(page, '.erb')}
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

# The url, which is relative to the rdoc page the guide is made from, pointed back at
# the original rdoc pages unless it refers to a page that also becomes a guide.
def guide_url(url, rdoc_dir, guide_dir, rdoc_pages)
  return url if url.empty? || url.start_with?('#', '//') || url =~ /\A[a-z][a-z0-9+.-]*:/i

  path, fragment = url.split('#', 2)
  return url if path.nil? || path.empty?

  target = (rdoc_dir + path).cleanpath
  return url if rdoc_pages.include?(target.to_s)

  begin
    path = target.relative_path_from(guide_dir).to_s
  rescue ArgumentError
    return url
  end

  fragment ? "#{path}##{fragment}" : path
end

# The name of the file rdoc documents, as a page title.
def titled(name)
  name.sub(/\.rdoc\b/, '').tr('_', ' ').gsub(/\S+/){|word| word.sub(/\A[a-z]/, &:upcase)}
end

# The website's header, which the pages generated from www/pages include as well.  Its
# links are full paths, so the same markup serves a guide at any depth.
def site_header
  @site_header ||= File.read(File.join(ROOT, 'www/header.html'))
end

# The page with the website's header and layout in place of rdoc's page header.
def with_site_header(html)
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

# The content of an rdoc page, as a guide.
def make_guide(html, guide, rdoc_page, rdoc_pages)
  rdoc_dir = Pathname.new(rdoc_page).dirname
  guide_dir = Pathname.new(guide).dirname

  html = html.gsub(/\b(href|src)=('|")([^'"]*)\2/) do
    "#{$1}=#{$2}#{guide_url($3, rdoc_dir, guide_dir, rdoc_pages)}#{$2}"
  end

  # Load the website's stylesheets instead of rdoc's.
  html = html.sub(%r{<link[^>]+href=('|")[^'"]*css/style\.css\1[^>]*>}) do
    STYLESHEETS.map do |stylesheet|
      "<link href='#{stylesheet}' media='screen' rel='stylesheet' type='text/css'>"
    end.join("\n")
  end

  # rdoc titles the page with the name of the file it documents.
  html = html.sub(%r{<title>(.*?)</title>}m){"<title>#{titled($1)}</title>"}

  # application.css styles the page through these classes.
  html = html.sub(/<html\b/, "<html class='html'")
  html = html.sub(/<body class='([^']*)'/){"<body class='#{$1} body'"}

  # Use the website's header and layout in place of rdoc's page header.
  with_site_header(html)
end

Dir.chdir(File.join(ROOT, 'www/public'))

pages = website_pages.select{|page| File.file?(page)}
abort "No website pages in www/public, run www/make_www.rb first" if pages.empty?
abort "www/public/#{RDOC_FILE_DIR} does not exist, run rake website_rdoc first" unless File.directory?(RDOC_FILE_DIR)

# Each guide, and the rdoc page it is made from.
guides = sources.to_h do |source|
  guide = guide_for(source)
  rdoc_page = File.join(RDOC_FILE_DIR, guide)
  abort "#{rdoc_page} does not exist, so rdoc did not generate a page for #{source}" unless File.file?(rdoc_page)
  [guide, rdoc_page]
end

rdoc_pages = Set.new(guides.values)

# Remove the guides from the previous run, so that guides for files that have been
# removed do not stay behind.  Every guide is README_rdoc.html or is in doc, so this
# never removes any of the website's own files.
FileUtils.rm_rf(guides.keys.map{|guide| guide.split('/').first}.uniq)

guides.each do |guide, rdoc_page|
  FileUtils.mkdir_p(File.dirname(guide))
  File.open(guide, 'wb'){|f| f.write(make_guide(File.read(rdoc_page), guide, rdoc_page, rdoc_pages))}
end

puts "Generated #{guides.length} guides"
check_links(pages)
