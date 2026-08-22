#!/usr/bin/env ruby
# Generates the guides: copies of the rdoc pages for the README and the .rdoc files in
# doc, carrying the website's header and stylesheets in place of rdoc's.

require 'fileutils'
require 'pathname'

ROOT = File.expand_path('..', File.dirname(File.absolute_path(__FILE__)))
RDOC_FILE_DIR = 'rdoc/files'
STYLESHEETS = %w'/css/application.css /css/rdoc.css'.freeze
Dir.chdir(File.join(ROOT, 'www/public'))

class Guide
  attr_reader :rdoc_path, :source_path, :target_path

  def initialize(rdoc_path)
    @rdoc_path = rdoc_path
    @source_path = File.join(RDOC_FILE_DIR, rdoc_path.sub(/\.rdoc\z/, '_rdoc.html'))
    @target_path = rdoc_path.sub(/\.rdoc\z/, '.html')
    p [@rdoc_path, @source_path, @target_path]
    raise "#{@source_path} does not exist, so rdoc did not generate a page for #{@rdoc_path}" unless File.file?(@source_path)
  end
end

class Guides
  def initialize(source_files)
    @rdoc_dir = Pathname.new(RDOC_FILE_DIR)
    @guides = source_files.map{|path| Guide.new(path)}
  end

  def make
    @guides.each do |guide|
      FileUtils.mkdir_p(File.dirname(guide.target_path))
      File.open(guide.target_path, 'wb'){|f| f.write(make_guide(guide))}
    end

    puts "Generated #{@guides.length} guides"
  end

  private

  def find_guide(source)
    @guides.find{|g| g.source_path == source}
  end

  def make_guide(guide)
    html = File.read(guide.source_path)

    # update relative links
    html = html.gsub(/\b(href|src)=('|")([^'"]*)\2/) do
      "#{$1}=#{$2}#{update_relative_link($3)}#{$2}"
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

  def update_relative_link(url)
    return url if url.empty? || url.start_with?('#', '/') || url =~ /\A[a-z][a-z0-9+.-]*:/i

    path, fragment = url.split('#', 2)
    return url if path.nil? || path.empty?

    target = (@rdoc_dir + path).cleanpath.to_s
    guide = find_guide(target)
    target = guide.target_path if guide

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
end

source_files = ['README.rdoc', *Dir.glob('doc/*.rdoc', base: ROOT).sort]
Guides.new(source_files).make
