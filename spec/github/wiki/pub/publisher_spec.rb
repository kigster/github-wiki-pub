# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Publisher do
  include_context "with a sample repo"

  let(:bare) { File.join(@sample_dir, "wiki.git") }

  def publish(**opts) = described_class.new(root:, remote: bare, **opts).call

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
    Dir.mktmpdir do |work|
      SampleRepo.git(@sample_dir, "clone", "--quiet", bare, work)
      File.write(File.join(work, "Mine.md"), "# Mine\n")
      SampleRepo.commit(work)
      SampleRepo.git(work, "push", "--quiet", "origin", "HEAD")
    end
    expect(publish).to have_attributes(commit: nil, pushed: false)
    expect(remote_files).to include("Mine.md", "Home.md")
  end

  it "commits and pushes nothing on a dry run" do
    expect(publish(dry_run: true)).to have_attributes(pushed: false, commit: be_a(String))
    expect(SampleRepo.git(bare, "for-each-ref")).to be_empty
  end

  it "explains how to create a wiki that does not exist" do
    expect { described_class.new(root:, remote: File.join(@sample_dir, "absent.git")).call }
      .to raise_error(Github::Wiki::Pub::Error, /does not exist yet.*Create the first page/m)
  end

  it "reports a push that fails" do
    shell = lambda do |argv, chdir:|
      next ["rejected", false] if argv.include?("push")

      out, status = Open3.capture2e(*argv, chdir:)
      [out, status.success?]
    end
    expect { described_class.new(root:, remote: bare, shell:).call }.to raise_error(/git push to .* failed: rejected/)
  end

  it "reports a commit that fails" do
    shell = lambda do |argv, chdir:|
      next ["", false] if argv.include?("commit")

      out, status = Open3.capture2e(*argv, chdir:)
      [out, status.success?]
    end
    expect { described_class.new(root:, remote: bare, shell:).call }.to raise_error(/git commit failed/)
  end

  describe "#remotes" do
    let(:cfg) { Github::Wiki::Pub::Site::Config.load("docs/wiki.yml", Github::Wiki::Pub::Site::Repo.new(root)) }

    it "tries SSH, then HTTPS with gh's credentials" do
      expect(described_class.new(root:).remotes(cfg)).to eq(["git@github.com:acme/widget.wiki.git", "https://github.com/acme/widget.wiki.git"])
    end

    it "borrows gh's login over HTTPS" do
      seen = []
      shell = ->(argv, chdir:) { seen << argv && ["", false] }
      expect { described_class.new(root:, shell:).call }.to raise_error(Github::Wiki::Pub::Error)
      expect(seen.last).to include("credential.helper=!gh auth git-credential", "https://github.com/acme/widget.wiki.git")
    end

    it "refuses a repo that is not on GitHub" do
      File.write(File.join(root, "docs/wiki.yml"), "project: { name: w, repo: 'https://gitlab.com/a/w' }\n")
      expect { described_class.new(root:).remotes(cfg) }.to raise_error(/not a GitHub URL/)
    end
  end
end
