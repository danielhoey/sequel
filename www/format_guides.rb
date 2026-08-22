#!/usr/bin/env ruby
# Formats the guides copied into www/public/doc by the copy_guides rake task, giving
# them the website's header and stylesheets in place of rdoc's.

ROOT = File.expand_path('..', File.dirname(File.absolute_path(__FILE__)))
GUIDE_DIR = 'doc'
RDOC_GUIDE_DIR = 'rdoc/files'
STYLESHEETS = %w'/css/application.css /css/rdoc.css'.freeze
Dir.chdir(File.join(ROOT, 'www/public'))

GUIDES = Dir[File.join(GUIDE_DIR, '*.html')].sort
SITE_HEADER = File.read(File.join(ROOT, 'www/header.html'))

def rdoc_dir(guide)
  name = File.basename(guide, '.html')
  in_doc = File.join(RDOC_GUIDE_DIR, GUIDE_DIR)
  File.file?(File.join(in_doc, "#{name}_rdoc.html")) ? in_doc : RDOC_GUIDE_DIR
end

def update_relative_link(url, rdoc_dir)
  return url if url.empty? || url.start_with?('#', '/') || url =~ /\A[a-z][a-z0-9+.-]*:/i

  path, fragment = url.split('#', 2)
  return url if path.nil? || path.empty?

  target = File.expand_path(path, "/#{rdoc_dir}")
  guide = File.join(GUIDE_DIR, File.basename(target).sub(/_rdoc\.html\z/, '.html'))
  target = "/#{guide}" if GUIDES.include?(guide)

  fragment ? "#{target}##{fragment}" : target
end

def replace_site_header(html)
  html = html.sub(/<body[^>]*>\n?/) do |body|
    "#{body}#{SITE_HEADER}<main class='main'>\n<div class='main__container'>\n"
  end

  html = html.sub(%r{<div class='header'>.*?(?=<div id='content'>)}m, '')

  close = "</div>\n</main>\n"
  if html.include?("<div id='footer'>")
    html.sub("<div id='footer'>", "#{close}<div id='footer'>")
  else
    html.sub('</body>', "#{close}</body>")
  end
end

def format_guide(html, rdoc_dir)
  # update relative links
  html = html.gsub(/\b(href|src)=('|")([^'"]*)\2/) do
    "#{$1}=#{$2}#{update_relative_link($3, rdoc_dir)}#{$2}"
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

GUIDES.each do |guide|
  html = format_guide(File.read(guide), rdoc_dir(guide))
  File.open(guide, 'wb'){|f| f.write(html)}
end

puts "Formatted #{GUIDES.length} guides"
