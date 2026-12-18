# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Discovery do
  around do |example|
    Dir.mktmpdir("gwp-discover") do |dir|
      @dir = File.realpath(dir)
      example.run
    end
  end

  def make(files, remote: nil)
    files.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(@dir, path)))
      File.write(File.join(@dir, path), text)
    end
    SampleRepo.git(@dir, "init", "--quiet", "--initial-branch", "trunk")
    SampleRepo.git(@dir, "remote", "add", "origin", remote) if remote
    Github::Wiki::Pub::Site::Repo.new(@dir)
  end

  def identity(files, **) = Github::Wiki::Pub::Discovery::Identity.new(make(files, **))

  def facts(id) = [id.name, id.title, id.tagline, id.repo_url].map { |f| [f.value, f.source] }

  describe Github::Wiki::Pub::Discovery::Identity do
    it "prefers the gemspec and the README's heading" do
      id = identity({ "README.md" => "# Widget ![badge](b.svg)\n\nIt widgets.\n",
                      "w.gemspec" => "s.name = 'widget'\ns.summary = \"Widgets\"\ns.homepage = 'https://github.com/acme/widget'\n",
                      "web/package.json" => '{"name": "web-part"}' })
      expect(facts(id)).to eq([%w[widget w.gemspec], ["Widget", "the README's first heading"], %w[Widgets w.gemspec],
                               ["https://github.com/acme/widget", "w.gemspec"]])
    end

    it "reads Cargo.toml" do
      id = identity({ "Cargo.toml" => "[package]\nname = \"crab\"\ndescription = \"Claws\"\nrepository = \"https://github.com/sea/crab\"\n\n[deps]\nname = \"no\"\n" })
      expect(facts(id)).to eq([%w[crab Cargo.toml], ["Crab", "the name"], %w[Claws Cargo.toml], ["https://github.com/sea/crab", "Cargo.toml"]])
    end

    it "reads package.json, with a repository mapping" do
      id = identity({ "package.json" => '{"name":"pkg","description":"Pack","repository":{"url":"git+https://github.com/n/pkg.git"}}' })
      expect(facts(id).values_at(0, 2, 3)).to eq([%w[pkg package.json], %w[Pack package.json], ["https://github.com/n/pkg", "package.json"]])
    end

    it "keeps the dots in a repository's name, and drops .git and any path after it" do
      urls = ["https://github.com/acme/foo.rb", "git+https://github.com/acme/foo.rb.git", "https://github.com/acme/foo.rb/tree/main#readme"]
      expect(urls.map { |u| identity({ "package.json" => %({"name":"foo","homepage":"#{u}"}) }).repo_url.value.tap { FileUtils.rm_rf(Dir.glob("#{@dir}/{*,.git}")) } })
        .to all(eq("https://github.com/acme/foo.rb"))
    end

    it "ignores a broken package.json and falls back to the remote" do
      id = identity({ "package.json" => "{" }, remote: "git@github.com:own/thing.git")
      expect(facts(id).values_at(0, 3)).to eq([["thing", "git remote origin"], ["https://github.com/own/thing", "git remote origin"]])
    end

    it "reads pyproject.toml, go.mod, mix.exs and a Rails application", :aggregate_failures do
      expect(identity({ "pyproject.toml" => "name = \"snake\"\ndescription = \"Hiss\"\nHomepage = \"https://github.com/z/snake\"\n" }).repo_url.value)
        .to eq("https://github.com/z/snake")
      FileUtils.rm_rf(Dir.glob("#{@dir}/{*,.git}"))
      expect(identity({ "go.mod" => "module github.com/g/gopher\n" }).name.value).to eq("gopher")
      FileUtils.rm_rf(Dir.glob("#{@dir}/{*,.git}"))
      expect(identity({ "mix.exs" => "app: :elixir_app,\ndescription: \"Mix\"" }).tagline.value).to eq("Mix")
      FileUtils.rm_rf(Dir.glob("#{@dir}/{*,.git}"))
      expect(identity({ "config/application.rb" => "module ShopFront\nend\n" }).name.value).to eq("shop_front")
    end

    it "falls back to the directory and the README's paragraph" do
      id = identity({ "README.md" => "# \n\n> [!NOTE]\n> skip\n\nA plain paragraph.\n" })
      expect(facts(id).values_at(0, 1, 2, 3)).to eq([[File.basename(@dir), "the directory name"], [Github::Wiki::Pub::Site::Markdown.titleize(File.basename(@dir)), "the name"],
                                                     ["A plain paragraph.", "the README's first paragraph"],
                                                     ["https://github.com/OWNER/#{File.basename(@dir)}", "a placeholder: set it"]])
    end
  end

  describe Github::Wiki::Pub::Discovery::Clusters do
    it "ranks dense documentation first and gives reasons for the rest", :aggregate_failures do
      cases = %w[a b c].to_h { |c| ["evals/cases/#{c}/plan.md", "# Plan\n"] }
      files = { "README.md" => "# R\n", "docs/one.md" => "# One\n", "docs/two.md" => "# Two\n", "docs/three.md" => "# 3\n",
                "docs/sub/lone.md" => "# Lone\n", "agents/a.md" => "---\nname: a\n---\n", "agents/b.md" => "---\nname: b\n---\n",
                "arch/x.md" => "```mermaid\n```\n", "arch/y.md" => "```mermaid\n```\n", "arch/before/x.md" => "# x\n", "arch/before/y.md" => "#\n",
                "a/b/c/d/e.md" => "", "a/b/c/d/f.md" => "", "solo/only.md" => "", "wiki/Home.md" => "",
                "set/one/x.md" => "", "set/one/y.md" => "", "set/two/x.md" => "", "set/two/y.md" => "", "set/three/x.md" => "", "set/three/y.md" => "" }
      clusters = described_class.new(make(files.merge(cases)), ignore: ["wiki"]).call
      found = clusters.to_h { |c| [c.dir, [c.size, c.kind, c.skip]] }
      expect(found.fetch("docs")).to eq([4, "collection", nil])
      expect(found.fetch("agents")).to eq([2, "frontmatter_table", nil])
      expect(found.fetch("arch")).to eq([2, "diagrams", nil])
      expect(found.fetch("arch/before").last).to eq("before/ looks like a frozen copy")
      expect(found.fetch("evals/cases").last).to eq("evals/ holds tests or tooling")
      expect(found.fetch("a/b/c/d").last).to eq("4 levels deep")
      expect(found.fetch("solo").last).to eq("only 1 file")
      expect(found.fetch("set/one").last).to match(/repeats under its siblings/)
      expect(found.keys).not_to include("wiki")
      expect(clusters.first.dir).to eq("docs")
    end
  end

  describe ".draft" do
    let(:sample) { SampleRepo.create(@dir, files: { "docs/wiki.yml" => nil, "docs/renderers.rb" => nil, "CONTRIBUTING.md" => "# How to help\n", "NOTES.md" => "no heading\n",
                                                   ".plans/a/x.md" => "", ".plans/a/y.md" => "", ".plans/b/x.md" => "", ".plans/b/y.md" => "" }) }

    it "drafts a config that builds", :aggregate_failures do
      yaml = described_class.draft(root: sample)
      expect(yaml).to include('name: "widget"   # from widget.gemspec', 'title: "Widget Works"   # from the README\'s first heading',
                              'ref: "main"', '- { file: "README.md", section: "Install" }', '- title: "How to help"', '- title: "Notes"')
      expect(yaml).to include('frontmatter_table:', '{"key":"name","as":"link"}', 'diagrams:', 'justfile: ["justfile"]',
                              'ci: [".circleci/config.yml",".github/workflows/broken.yml",".github/workflows/ci.yml"]')
      expect(yaml).to include("# .plans/: 4 documents in 2 folders, left out: .plans/ holds tests or tooling")
      expect(yaml).to include('exclude: ["docs/architecture/**/*.md","docs/decisions/**/*.md"]').or include('collection: { glob: "docs/decisions/*.md" }')
      File.write(File.join(sample, "docs/wiki.yml"), yaml)
      outcome = Github::Wiki::Pub::Site.generate(root: sample, format: false)
      expect(outcome.files.map { |f| File.basename(f) }).to include("Overview.md", "How-to-help.md", "Development.md", "Documentation-Drift.md")
    end

    it "drafts a config whose wiki, written under docs/, builds the same twice and passes check", :aggregate_failures do
      File.write(File.join(sample, "docs/wiki.yml"), described_class.draft(root: sample, out: "docs/wiki"))
      site = Github::Wiki::Pub::Site
      site.generate(root: sample, format: false)
      expect(site.check(root: sample, format: false).stale).to be_empty
      first = Dir.glob(File.join(sample, "docs/wiki/*.md")).to_h { |f| [f, File.read(f)] }
      site.generate(root: sample, format: false)
      expect(Dir.glob(File.join(sample, "docs/wiki/*.md")).to_h { |f| [f, File.read(f)] }).to eq(first)
      expect(File.read(File.join(sample, "docs/wiki/Documentation-Drift.md"))).not_to include("docs/wiki/")
    end

    it "falls back to the current branch, then main" do
      make({})
      expect(described_class.default_branch(@dir)).to eq("main").or eq("trunk")
    end
  end
end
