# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Config do
  include_context "with a sample repo"

  def load(yaml)
    File.write(File.join(root, "docs/wiki.yml"), yaml)
    described_class.load("docs/wiki.yml", Github::Wiki::Pub::Site::Repo.new(root))
  end

  it "reads the project and its defaults", :aggregate_failures do
    cfg = load("project: { name: my-thing, repo: 'https://github.com/a/b/' }\npages: [{ title: A }]\n")
    expect([cfg.title, cfg.repo_url, cfg.ref, cfg.out, cfg.sidebar_depth, cfg.tagline]).to eq(["My Thing", "https://github.com/a/b", "main", "wiki", 3, ""])
    expect([cfg.allow_commands?, cfg.renderers, cfg.home, cfg.drift]).to eq([false, nil, {}, {}])
    expect(cfg.footer).to include("{title}")
  end

  it "lists every mistake at once" do
    yaml = <<~YAML
      project: { name: "" }
      pages:
        - title: A
          colour: red
          parent: Nobody
          from:
            - { file: x.md, bogus: 1 }
            - { section: S }
            - plain
        - title: A
        - { purpose: untitled }
        - not a mapping
    YAML
    expect { load(yaml) }.to raise_error(Github::Wiki::Pub::Error) { |e|
      expect(e.message.lines.map(&:strip)).to include(
        "- project.name is required", "- project.repo is required", '- two pages are titled "A"',
        '- page "A" has an unknown key "colour"', '- page "A" names a parent "Nobody" that no page has as its title',
        '- page "A" from[0] has an unknown key "bogus"', '- page "A" from[0] needs section, preamble or whole',
        '- page "A" from[1] needs a file or a command', '- page "A" from[2] must be a mapping',
        "- pages[2] has no title", "- pages[3] must be a mapping"
      )
    }
  end

  def problems(yaml)
    load(yaml)
    []
  rescue Github::Wiki::Pub::Error => e
    e.message.lines.drop(1).map { |l| l.strip.delete_prefix("- ") }
  end

  let(:minimal) { "project: { name: a, repo: 'https://github.com/a/a' }\n" }

  it "names an unknown top-level key, and the allowed ones, instead of building no pages", :aggregate_failures do
    expect(problems("#{minimal}page:\n  - title: A\n")).to eq([
      'the config has an unknown key "page" (allowed: project, home, sidebar, footer, renderers, drift, pages)',
      "pages is required, and must list at least one page"
    ])
  end

  it "refuses a config with no pages" do
    expect(problems("#{minimal}pages: []\n")).to eq(["pages is required, and must list at least one page"])
  end

  it "checks the project's keys and their types", :aggregate_failures do
    expect(problems("project: { name: a, repo: r, colour: red, out: 5, allow_commands: 'true' }\npages: [{ title: A }]\n")).to eq([
      'project has an unknown key "colour" (allowed: name, title, tagline, repo, ref, out, allow_commands)',
      "project.out must be a string", 'project.allow_commands must be true or false, not "true"'
    ])
    expect(problems("project: foo\npages: [{ title: A }]\n")).to eq(["project must be a mapping"])
    expect(problems("pages: [{ title: A }]\n")).to eq(["project is required"])
  end

  it "checks the shape of each section rather than crashing on it", :aggregate_failures do
    expect(problems("#{minimal}home:\nsidebar: 3\nfooter: [x]\nrenderers: 1\ndrift: x\npages: [{ title: A }]\n")).to eq([
      "home must be a mapping", "sidebar must be a mapping", "footer must be a string", "renderers must be a string",
      "drift must be a mapping"
    ])
    expect(problems("#{minimal}home: { intro: x, form: [] , from: [{ file: a.md }] }\nsidebar: { depth: deep, width: 2 }\n" \
                    "drift: { uncoverd: x }\npages: [{ title: A }]\n")).to eq([
      'home has an unknown key "form" (allowed: intro, from)', "home from[0] needs section, preamble or whole",
      'sidebar has an unknown key "width" (allowed: depth)', "sidebar.depth must be a whole number",
      'drift has an unknown key "uncoverd" (allowed: uncovered, exempt)'
    ])
  end

  it "checks the shape of each page type", :aggregate_failures do
    yaml = <<~YAML
      #{minimal}pages:
        - { title: A, collection: "docs/*.md" }
        - { title: B, collection: { globs: "x" } }
        - { title: C, frontmatter_table: { glob: x } }
        - { title: D, diagrams: {} }
        - { title: E, justfile: { a: 1 }, ci: [x, 2], from: { file: x } }
    YAML
    expect(problems(yaml)).to eq([
      'page "A" collection must be a mapping',
      'page "B" collection has an unknown key "globs" (allowed: glob, files, exclude)', 'page "B" collection needs glob or files',
      'page "C" frontmatter_table needs columns', 'page "D" diagrams needs glob',
      'page "E" justfile must be a path or a list of paths', 'page "E" ci must be a path or a list of paths',
      'page "E" from must be a list'
    ])
  end

  it "finds pages whose parents loop, which no top-level page reaches", :aggregate_failures do
    yaml = "#{minimal}pages:\n  - { title: Top }\n  - { title: A, parent: B }\n  - { title: B, parent: A }\n  - { title: Self, parent: Self }\n"
    expect(problems(yaml)).to eq([
      'page "A" never reaches a top-level page: A → B → A', 'page "B" never reaches a top-level page: B → A → B',
      'page "Self" never reaches a top-level page: Self → Self'
    ])
  end

  it "accepts YAML anchors, and names the file for any YAML error", :aggregate_failures do
    expect(problems("#{minimal}pages:\n  - &a { title: A }\n  - { title: B, parent: A }\n")).to be_empty
    expect { load("#{minimal}when: 2026-01-02\n") }.to raise_error(%r{docs/wiki.yml is not valid YAML: Tried to load unspecified class: Date})
  end

  it "allows commands only for allow_commands: true itself, whatever reaches it", :aggregate_failures do
    allows = ->(value) { described_class.new({ "project" => { "allow_commands" => value } }, "x.yml").allow_commands? }
    expect([true, "true", "yes", 1].map(&allows)).to eq([true, false, false, false])
  end

  it "rejects the repo placeholder init writes when it finds no URL" do
    expect { load("project: { name: a, repo: 'https://github.com/OWNER/a' }\npages: [{ title: A }]\n") }
      .to raise_error(/project.repo is still init's placeholder/)
  end

  it "rejects pages that are not a list" do
    expect { load("project: { name: a, repo: b }\npages: {}\n") }.to raise_error(/pages must be a list/)
  end

  it "rejects YAML that is not a mapping, or not YAML", :aggregate_failures do
    expect { load("- a\n") }.to raise_error(/must be a YAML mapping/)
    expect { load("a: [\n") }.to raise_error(/is not valid YAML/)
  end

  it "says how to start when the file is missing" do
    expect { described_class.load("nope.yml", Github::Wiki::Pub::Site::Repo.new(root)) }.to raise_error(/run `gwp wiki init` first/)
  end
end
