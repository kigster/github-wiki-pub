# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Config do
  include_context "with a sample repo"

  def load(yaml)
    File.write(File.join(root, "docs/wiki.yml"), yaml)
    described_class.load("docs/wiki.yml", Github::Wiki::Pub::Site::Repo.new(root))
  end

  it "reads the project and its defaults", :aggregate_failures do
    cfg = load("project: { name: my-thing, repo: 'https://github.com/a/b/' }\npages: []\n")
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
