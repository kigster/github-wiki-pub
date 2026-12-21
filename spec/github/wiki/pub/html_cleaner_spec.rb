# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::HtmlCleaner do
  subject(:result) { cleaner.clean(WikiHtml::DOCUMENT) }

  let(:cleaner) { described_class.new(**options) }
  let(:options) { {} }
  let(:html) { result.html }

  let(:one_block) { { starts: 1, ends: 1, scripts: 1 } }

  # How many head blocks, end markers and scripts the <head> holds.
  def head_counts(doc)
    head = doc[%r{<head>.*</head>}m]
    {
      starts: head.scan(described_class::HEAD_MARKER).size,
      ends: head.scan(described_class::HEAD_END_MARKER).size,
      scripts: head.scan(/<script\b/).size
    }
  end

  its(:counts) { is_expected.to eq(admonitions: 2, mermaid: 2, headers: 1) }

  describe "admonitions" do
    it "turns each admonition into a colored callout with an icon" do
      expect(html).to include('<div class="admonition admonition-note">')
        .and include('<i class="fa-solid fa-circle-info"></i> Note')
        .and include('<i class="fa-solid fa-circle-xmark"></i> Caution')
    end

    it "keeps the admonition's content" do
      expect(html).to include("<strong>Generated page</strong> — do not edit.</p>")
    end

    it "leaves ordinary quotes alone" do
      expect(html).to include("<blockquote>\n<p>An ordinary quote.</p>")
    end

    it "leaves no [!TYPE] markers behind" do
      expect(html).not_to match(/\[!(NOTE|CAUTION)\]/)
    end
  end

  describe "mermaid" do
    it "converts a highlighted diagram into a mermaid block, unescaped once" do
      expect(html).to include(%(<pre class="mermaid">\n  flowchart LR\n      A --&gt; B\n</pre>))
    end

    it "rewrites front-matter as an init directive for mermaid 9" do
      expect(html).to include("%%{init: {&quot;theme&quot;:&quot;base&quot;}}%%\n  %% title: Deploy\n  flowchart TD")
    end

    it "leaves YAML blocks that are not diagrams alone" do
      expect(html).to include(%(<pre class="hljs">---\nname: skill-name\n---</pre>))
    end

    it "leaves ordinary code alone" do
      expect(html).to include(%(<pre class="hljs">puts "hello"</pre>))
    end

    it "loads mermaid 9 once, before </body>", :aggregate_failures do
      expect(html.scan("mermaid@9/dist").size).to eq(1)
      expect(html).to match(%r{mermaid\.initialize.*</script>\n</body>}m)
    end

    context "with mermaid 11" do
      let(:options) { { mermaid_version: 11 } }

      it "keeps the front-matter, which mermaid 11 reads itself" do
        expect(html).to include("  ---\n  config:\n    theme: &#39;base&#39;\n  title: Deploy\n  ---")
      end

      it "loads mermaid 11" do
        expect(html).to include("mermaid@11/dist")
      end
    end

    context "when the document has no diagrams" do
      subject(:result) { cleaner.clean("<html><head></head><body></body></html>") }

      it "does not load mermaid" do
        expect(html).not_to include("mermaid.initialize")
      end
    end

    context "without </body>" do
      subject(:result) { cleaner.clean(%(<pre class="hljs">graph TD\n  A</pre>)) }

      it "appends the script" do
        expect(html).to end_with("</script>\n")
      end
    end
  end

  describe "duplicate headers" do
    it "drops the <h1> without an id and keeps the page anchor", :aggregate_failures do
      expect(html).to include(%(<p class="page" id="Home"></p>\n<!-- generated-by: bin/wiki-gen -->\n<h1 id="home">Home</h1>))
      expect(html).not_to include("<h1>Home</h1>")
    end
  end

  describe "styles" do
    it "loads the font and Font Awesome" do
      expect(html).to include("family=Nunito:").and include("font-awesome/6.5.2")
    end

    it "sizes the page, navigation and content" do
      expect(html).to include(".container { width: 95% !important;")
        .and include(".col-md-3 { width: 20%; }")
        .and include(".col-md-9 { width: 80%; padding-left: 30px; }")
        .and include("width: calc(19vw - 15px) !important;")
    end

    it "gives phones full-width content and a hamburger dropdown for the sidebar" do
      expect(html).to include("@media screen and (max-width: 991px)")
        .and include(".navbar-toggle { display: block !important; }")
        .and include("body.gwp-nav-open #documentation-container > .row > .col-md-3 { display: block; }")
        .and include("max-height: calc(100vh - 51px); overflow-y: auto;")
        .and include('button.removeAttribute("data-toggle")')
    end

    it "points the hamburger's aria-controls at the sidebar it opens" do
      expect(html).to include('button.setAttribute("aria-controls", sidebar.id);')
    end

    it "closes the dropdown at the width where the desktop layout starts", :aggregate_failures do
      mobile_max = html[/@media screen and \(max-width: (\d+)px\)/, 1].to_i
      desktop_min = html[/@media \(min-width: (\d+)px\)/, 1].to_i
      expect(html[/window\.innerWidth >= (\d+)\)/, 1].to_i).to eq(desktop_min)
      expect(desktop_min).to eq(mobile_max + 1)
    end

    context "with custom sizes and font" do
      let(:options) { { page_width: 90, nav_width: 25, content_padding: 12, font: "Open Sans" } }

      it "uses them" do
        expect(html).to include("family=Open+Sans:")
          .and include("font-family: 'Open Sans'")
          .and include(".container { width: 90% !important;")
          .and include(".col-md-9 { width: 75%; padding-left: 12px; }")
          .and include("width: calc(22.5vw - 15px) !important;")
      end
    end
  end

  describe "idempotence" do
    it "changes nothing on a second run", :aggregate_failures do
      second = cleaner.clean(html)
      expect(second.html).to eq(html)
      expect(second.counts).to eq(admonitions: 0, mermaid: 0, headers: 0)
    end

    it "replaces its own styles and script when settings change", :aggregate_failures do
      again = described_class.new(page_width: 80, mermaid_version: 11).clean(html).html
      expect(head_counts(again)).to eq(one_block)
      expect(again.scan("mermaid.initialize").size).to eq(1)
      expect(again).to include("width: 80% !important").and include("mermaid@11")
    end

    it "replaces the head block written by wiki-html-polish.rb" do
      legacy = WikiHtml::DOCUMENT.sub("</head>", "<!-- wiki-html-polish:head -->\n<style>\nold\n</style>\n</head>")
      expect(cleaner.clean(legacy).html).not_to include("wiki-html-polish")
    end

    it "replaces its own older head block, which ended at </style>", :aggregate_failures do
      older = WikiHtml::DOCUMENT.sub("</head>", "<!-- github-wiki-pub:head -->\n<style>\nold\n</style>\n</head>")
      cleaned = cleaner.clean(older).html
      expect(cleaned).not_to include("<style>\nold\n")
      expect(head_counts(cleaned)).to eq(one_block)
    end
  end

  # Two copies of the nav script attach two click handlers, so each tap on the
  # hamburger opens the sidebar and closes it again. Whatever the input, a clean
  # must leave exactly one head block and one script in <head>.
  describe "head block replacement" do
    # How 0.1.0 replaced its head block: it stopped at the first </style>.
    let(:clean_like_v010) do
      lambda do |doc|
        doc.sub(%r{<!-- (?:github-wiki-pub|wiki-html-polish):head -->.*?</style>\n}m, "")
           .sub("</head>", "<!-- github-wiki-pub:head -->\n<style>\nold\n</style>\n</head>")
      end
    end

    it "guards the script so a second copy attaches no handlers" do
      expect(html).to include('if (button.dataset.gwpNav) return;')
        .and include('button.dataset.gwpNav = "1";')
    end

    it "leaves one block in a cleaned file converted to CRLF and cleaned again" do
      expect(head_counts(cleaner.clean(html.gsub("\n", "\r\n")).html)).to eq(one_block)
    end

    it "leaves one block when the end marker has no newline after it" do
      squashed = html.sub("#{described_class::HEAD_END_MARKER}\n", described_class::HEAD_END_MARKER)
      expect(head_counts(cleaner.clean(squashed).html)).to eq(one_block)
    end

    it "removes the script and end marker that a 0.1.0 re-clean orphans", :aggregate_failures do
      round_trip = cleaner.clean(clean_like_v010.call(html)).html
      expect(head_counts(round_trip)).to eq(one_block)
      expect(round_trip).to eq(html)
    end

    it "leaves one block after two 0.1.0 round trips" do
      twice = clean_like_v010.call(cleaner.clean(clean_like_v010.call(html)).html)
      expect(cleaner.clean(twice).html).to eq(html)
    end

    it "replaces a 0.1.0 block in a file with CRLF line endings" do
      crlf = clean_like_v010.call(WikiHtml::DOCUMENT).gsub("\n", "\r\n")
      expect(cleaner.clean(crlf).html).not_to include("old\r\n</style>")
    end

    it "keeps what lies between an older block and a current one" do
      older_first = html.sub("<head>\n", "<head>\n<!-- github-wiki-pub:head -->\n<style>\nold\n</style>\n")
      expect(cleaner.clean(older_first).html).to eq(html)
    end

    it "replaces every block when a file holds two" do
      doubled = html.sub("</head>", "#{html[described_class::HEAD_BLOCK]}</head>")
      expect(head_counts(cleaner.clean(doubled).html)).to eq(one_block)
    end

    it "leaves one block and one script after cleaning five times" do
      cleaned = 5.times.reduce(WikiHtml::DOCUMENT) { |doc, _| cleaner.clean(doc).html }
      expect(head_counts(cleaned)).to eq(one_block)
    end
  end

  context "with every step turned off" do
    let(:options) { { admonitions: false, mermaid: false, dedupe_headers: false, styles: false } }

    it "returns the document unchanged" do
      expect(html).to eq(WikiHtml::DOCUMENT)
    end
  end

  describe "validation" do
    it "rejects unknown options" do
      expect { described_class.new(colour: true) }.to raise_error(ArgumentError, /unknown options: colour/)
    end

    it "rejects out-of-range widths" do
      expect { described_class.new(page_width: 120) }.to raise_error(ArgumentError, /page_width/)
    end

    it "rejects a blank font" do
      expect { described_class.new(font: " ") }.to raise_error(ArgumentError, /font/)
    end
  end
end
