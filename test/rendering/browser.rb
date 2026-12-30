# frozen_string_literal: true

require 'cgi/escape'
require 'json'
require 'timeout'
require 'tmpdir'

# Lays out HTML documents in headless Chrome and returns the boxes of their `[id]` elements.
# One launch measures every document: starting Chrome costs more than all the layouts together.
module Browser
  EXECUTABLES = %w[google-chrome google-chrome-stable chromium chromium-browser].freeze
  FLAGS = %w[--headless=new --disable-gpu --no-first-run --hide-scrollbars --virtual-time-budget=2000 --dump-dom].freeze
  TIMEOUT = 60

  Box = Struct.new(:left, :top, :width, :height, keyword_init: true) do
    def right = left + width
    def middle = top + (height / 2.0)
  end

  # `cell` is the element itself, `column` the inline-block box around it.
  Element = Struct.new(:cell, :column, keyword_init: true)
  Page = Struct.new(:scroll_width, :elements, keyword_init: true)

  # Frames, not windows: a Chrome window cannot be narrower than 500 px.
  SCRIPT = <<~JS
    addEventListener('load', () => {
      const box = (node) => {
        if (!node) return null;
        const { left, top, width, height } = node.getBoundingClientRect();
        return { left, top, width, height };
      };
      const pages = {};
      for (const frame of document.querySelectorAll('iframe')) {
        const elements = {};
        for (const node of frame.contentDocument.querySelectorAll('[id]')) {
          elements[node.id] = { cell: box(node), column: box(node.closest('.column, .x_column')) };
        }
        pages[frame.name] = { scroll_width: frame.contentDocument.documentElement.scrollWidth, elements };
      }
      document.body.replaceChildren(encodeURIComponent(JSON.stringify(pages)));
    });
  JS

  module_function

  def executable
    return ENV.fetch('CHROME_BIN', nil) if ENV['CHROME_BIN'].to_s != ''

    ENV.fetch('PATH').split(File::PATH_SEPARATOR).product(EXECUTABLES).map { |parts| File.join(*parts) }.find { |path| File.executable?(path) }
  end

  # documents: { name => [viewport width, html] }
  def measure(documents)
    Dir.mktmpdir do |dir|
      page = File.join(dir, 'page.html')
      File.write(page, host_page(documents))
      parse(dump_dom("--user-data-dir=#{File.join(dir, 'profile')}", "file://#{page}", log: File.join(dir, 'chrome.log')))
    end
  end

  def host_page(documents)
    frames = documents.map do |name, (width, html)|
      %(<iframe name="#{name}" style="border:0;width:#{width}px;height:2000px" srcdoc="#{CGI.escapeHTML(html)}"></iframe>)
    end
    "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><script>#{SCRIPT}</script></head><body>#{frames.join}</body></html>"
  end

  def dump_dom(*arguments, log:)
    io = IO.popen([executable, *FLAGS, *arguments, { err: log, pgroup: true }])
    Timeout.timeout(TIMEOUT) { io.read }
  rescue Timeout::Error
    raise "Chrome did not answer within #{TIMEOUT} s: #{File.read(log)}"
  ensure
    # Its helper processes may outlive the dump and still write to the profile being deleted.
    Process.kill('KILL', -io.pid) if io
    io&.close
  end

  def parse(dom)
    payload = dom[%r{<body>(%7B.*?)</body>}m, 1] || raise("Chrome returned no measure: #{dom[0, 500]}")
    JSON.parse(CGI.unescapeURIComponent(payload)).transform_values do |page|
      Page.new(
        scroll_width: page['scroll_width'],
        elements: page['elements'].transform_values { |boxes| Element.new(**boxes.to_h { |key, box| [key.to_sym, box && Box.new(**box)] }) }
      )
    end
  end
end
