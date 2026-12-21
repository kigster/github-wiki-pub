# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Publisher do
  include_context "with a sample repo"

  let(:bare) { File.join(@sample_dir, "wiki.git") }

  # format: false, so what is pushed does not depend on whether this
  # machine has mdformat (see writer_spec for that).
  def publish(**opts) = described_class.new(root:, remote: bare, format: false, **opts).call

  def remote_files
    out = SampleRepo.git(bare, "ls-tree", "--name-only", "HEAD")
    out.lines.map(&:chomp)
  end

  before do
    root
    SampleRepo.git(@sample_dir, "init", "--quiet", "--bare", "--initial-branch", "master", bare)
  end

  it "pushes the pages to an empty wiki", :aggregate_failures do
    outcome = publish
    expect(outcome).to have_attributes(remote: bare, pushed: true, commit: match(/\A\h{7,}\z/))
    expect(remote_files).to include("Home.md", "_Sidebar.md", "Widget-Core.md")
    expect(SampleRepo.git(bare, "show", "HEAD:Overview.md")).to include("[guide](User-Guide)")
    expect(SampleRepo.git(bare, "log", "-1", "--format=%an %s")).to eq("gwp Regenerate the Widget Works wiki from main\n")
  end

  it "keeps hand-written pages and says when nothing changed", :aggregate_failures do
    publish
    push_to_wiki("Mine.md" => "# Mine\n")
    expect(publish).to have_attributes(commit: nil, pushed: false)
    expect(remote_files).to include("Mine.md", "Home.md")
  end

  # Push +files+ (name => content, or name => [:symlink, target]) to the wiki.
  def push_to_wiki(files)
    Dir.mktmpdir do |work|
      SampleRepo.git(@sample_dir, "clone", "--quiet", bare, work)
      files.each do |name, content|
        path = File.join(work, name)
        FileUtils.rm_f(path)
        content.is_a?(Array) ? File.symlink(content.last, path) : File.write(path, content)
      end
      SampleRepo.commit(work)
      SampleRepo.git(work, "push", "--quiet", "origin", "HEAD")
    end
  end

  it "removes the pages it or bin/wiki-gen wrote that are gone, and keeps hand-written ones", :aggregate_failures do
    publish
    push_to_wiki("Stale.md" => "#{Github::Wiki::Pub::Site::Writer::MARKER}\nold\n",
                 "Legacy.md" => "<!-- generated-by: bin/wiki-gen -->\nold\n", "Mine.md" => "# Mine\n")
    expect(publish).to have_attributes(pushed: true)
    expect(remote_files).to include("Mine.md", "Home.md").and exclude("Stale.md", "Legacy.md")
  end

  describe "a wiki page that is a symlink" do
    let(:victim) { File.join(@sample_dir, "victim.txt") }

    before do
      File.write(victim, "precious\n")
      publish
      push_to_wiki("Home.md" => [:symlink, victim])
    end

    it "is replaced, never written through, and reported", :aggregate_failures do
      outcome = publish
      expect(File.read(victim)).to eq("precious\n")
      expect(SampleRepo.git(bare, "ls-tree", "HEAD", "Home.md")).to start_with("100644 blob")
      expect(SampleRepo.git(bare, "show", "HEAD:Home.md")).to start_with(Github::Wiki::Pub::Site::Writer::MARKER)
      expect(outcome.problems).to include("the wiki's Home.md is a symlink; replaced it with the generated page")
    end
  end

  it "reports a hand-written page it replaces, other than Home" do
    publish
    push_to_wiki("Agents.md" => "# Mine\n", "Home.md" => "# Placeholder\n")
    expect(publish.problems).to include("the wiki's Agents.md was written by hand; replaced it with the generated page")
      .and(satisfy { |problems| problems.none?(/Home\.md/) })
  end

  it "refuses a page name that would resolve outside the clone" do
    Dir.mktmpdir do |dir|
      expect { described_class.new(root:).send(:inside!, File.join(dir, "clone").tap { |c| Dir.mkdir(c) }, "../x.md") }
        .to raise_error(Github::Wiki::Pub::Error, /resolves outside the wiki clone/)
    end
  end

  it "commits and pushes nothing on a dry run" do
    expect(publish(dry_run: true)).to have_attributes(pushed: false, commit: be_a(String))
    expect(SampleRepo.git(bare, "for-each-ref")).to be_empty
  end

  it "blames --remote, not the GitHub wiki, when an explicit remote is missing, and quotes git", :aggregate_failures do
    expect { described_class.new(root:, remote: File.join(@sample_dir, "absent.git"), format: false).call }
      .to raise_error(Github::Wiki::Pub::Error, /no repository at .*absent\.git; check --remote.*git said:\n  .*absent\.git: fatal: repository/m) { |e|
        expect(e.message).not_to include("Create the first page")
      }
  end

  it "takes GitHub's 'Repository not found' for a missing wiki" do
    shell = ->(argv, chdir:) { argv.include?("clone") ? ["ERROR: Repository not found.\nfatal: Could not read from remote repository.", false] : ["", true] }
    expect { described_class.new(root:, shell:, format: false).call }.to raise_error(/does not exist yet/)
  end

  it "keeps the first-page advice when --remote names another GitHub wiki", :aggregate_failures do
    shell = ->(argv, chdir:) { argv.include?("clone") ? ["ERROR: Repository not found.", false] : ["", true] }
    expect { described_class.new(root:, shell:, remote: "git@github.com:acme/other.wiki.git", format: false).call }
      .to raise_error(Github::Wiki::Pub::Error) { |e|
        expect(e.message).to include("git@github.com:acme/other.wiki.git does not exist yet", "https://github.com/acme/other/wiki")
        expect(e.message).not_to include("check --remote")
      }
  end

  it "shows git's output, not the first-page advice, for any other clone failure", :aggregate_failures do
    shell = ->(argv, chdir:) { argv.include?("clone") ? ["fatal: unable to access: Could not resolve host: github.com", false] : ["", true] }
    expect { described_class.new(root:, shell:, format: false).call }.to raise_error(Github::Wiki::Pub::Error) { |e|
      expect(e.message).to start_with("could not clone the wiki repository; git said:")
      expect(e.message).to include("git@github.com:acme/widget.wiki.git: fatal: unable to access: Could not resolve host")
      expect(e.message).not_to include("does not exist yet")
    }
  end

  it "reports a push that fails" do
    shell = lambda do |argv, chdir:|
      next ["rejected", false] if argv.include?("push")

      out, status = Open3.capture2e(*argv, chdir:)
      [out, status.success?]
    end
    expect { described_class.new(root:, remote: bare, format: false, shell:).call }.to raise_error(/git push to .* failed: rejected/)
  end

  # A shell that fails the git step +step+ and runs every other.
  def failing(step)
    lambda do |argv, chdir:|
      next ["fatal: Unable to create '.git/index.lock': File exists.", false] if argv[1..].find { |a| !a.start_with?("-") && !a.include?("=") } == step

      out, status = Open3.capture2e(*argv, chdir:)
      [out, status.success?]
    end
  end

  %w[add status commit rev-parse].each do |step|
    it "fails, rather than saying it is current, when git #{step} fails" do
      expect { described_class.new(root:, remote: bare, format: false, shell: failing(step)).call }
        .to raise_error(Github::Wiki::Pub::Error, /git #{step} failed in the wiki clone: fatal: Unable to create/)
    end
  end

  it "names the --ref it built from in the commit message" do
    publish(ref: "v1.2")
    expect(SampleRepo.git(bare, "log", "-1", "--format=%s")).to eq("Regenerate the Widget Works wiki from v1.2\n")
  end

  describe "#remotes" do
    let(:cfg) { Github::Wiki::Pub::Site::Config.load("docs/wiki.yml", Github::Wiki::Pub::Site::Repo.new(root)) }

    it "tries SSH, then HTTPS with gh's credentials" do
      expect(described_class.new(root:).remotes(cfg)).to eq(["git@github.com:acme/widget.wiki.git", "https://github.com/acme/widget.wiki.git"])
    end

    it "borrows gh's login over HTTPS" do
      seen = []
      shell = ->(argv, chdir:) { seen << argv && ["", false] }
      expect { described_class.new(root:, shell:, format: false).call }.to raise_error(Github::Wiki::Pub::Error)
      expect(seen.last).to include("credential.helper=!gh auth git-credential", "https://github.com/acme/widget.wiki.git")
    end

    it "refuses a repo that is not on GitHub" do
      File.write(File.join(root, "docs/wiki.yml"), "project: { name: w, repo: 'https://gitlab.com/a/w' }\npages: [{ title: A }]\n")
      expect { described_class.new(root:).remotes(cfg) }.to raise_error(/not a GitHub URL/)
    end
  end
end
