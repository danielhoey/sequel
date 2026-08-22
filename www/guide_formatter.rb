# Formats the guides copied into the website by the copy_guides rake task, giving
# them the website's header and stylesheets in place of rdoc's.
# All paths are relative to the directory containing the Rakefile.

class GuideFormatter
  HEADER_FILE = 'www/header.html'
  STYLESHEETS = %w'/css/application.css /css/rdoc.css'.freeze

  # guide_dir      : the directory holding the copied guides
  # rdoc_guide_dir : the rdoc file directory the guides were copied from
  def initialize(guide_dir, rdoc_guide_dir)
    @guide_dir = guide_dir
    @rdoc_guide_dir = rdoc_guide_dir
    @public_dir = File.dirname(guide_dir)
    @site_header = File.read(HEADER_FILE)
    @guides = Dir[File.join(guide_dir, '*.html')].map{|guide| File.basename(guide)}
  end

  # Formats the given HTML file in place.
  def format(guide)
    html = format_guide(File.read(guide), rdoc_dir(guide))
    File.open(guide, 'wb'){|f| f.write(html)}
    puts "Reformatted #{guide}"
  end

  private

  # The url the website serves the given file or directory at.
  def url(path)
    path.sub(/\A#{@public_dir}/, '')
  end

  def rdoc_dir(guide)
    name = File.basename(guide, '.html')
    in_doc = File.join(@rdoc_guide_dir, File.basename(@guide_dir))
    File.file?(File.join(in_doc, "#{name}_rdoc.html")) ? in_doc : @rdoc_guide_dir
  end

  def update_relative_link(link, rdoc_dir)
    return link if link.empty? || link.start_with?('#', '/') || link =~ /\A[a-z][a-z0-9+.-]*:/i

    path, fragment = link.split('#', 2)
    return link if path.nil? || path.empty?

    target = File.expand_path(path, url(rdoc_dir))
    guide = File.basename(target).sub(/_rdoc\.html\z/, '.html')
    target = url(File.join(@guide_dir, guide)) if @guides.include?(guide)

    fragment ? "#{target}##{fragment}" : target
  end

  def replace_site_header(html)
    html = html.sub(/<body[^>]*>\n?/) do |body|
      "#{body}#{@site_header}<main class='main'>\n<div class='main__container'>\n"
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
end
