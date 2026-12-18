# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Writer do
  include_context "with a sample repo"

  def status(ok, code = ok ? 0 : 1) = instance_double(Process::Status, success?: ok, exitstatus: code)

  def generate = Github::Wiki::Pub::Site.generate(root:, format: true)

  def mdformat_version(text, ok: true)
    allow(Open3).to receive(:capture2e).with("mdformat", "--version").and_return([text, status(ok)])
  end

  before do
    root
    allow(Open3).to receive(:capture2e).with("mdformat", "--wrap", "keep", any_args).and_return(["", status(true)])
  end

  {
    "mdformat 0.7.22 (mdformat_tables 1.0.0, mdformat-gfm 1.0.0)" => true,
    "mdformat 0.7.17 (mdformat_gfm: 0.3.6)" => true,
    "mdformat 0.7.22 (mdformat_tables 1.0.0, mdformat_gfm_alerts 2.1.0)" => false,
    "mdformat 0.7.22" => false
  }.each do |version, runs|
    it "#{runs ? 'formats' : 'does not format'} when mdformat --version prints #{version.inspect}", :aggregate_failures do
      mdformat_version(version)
      expect(generate.formatted).to be(runs)
      expect(Open3).to have_received(:capture2e).with("mdformat", "--wrap", "keep", any_args).exactly(runs ? 1 : 0).times
    end
  end

  it "does not format when mdformat --version fails" do
    mdformat_version("mdformat-gfm 1.0.0", ok: false)
    expect(generate.formatted).to be(false)
  end

  it "does not format when mdformat is not installed" do
    allow(Open3).to receive(:capture2e).with("mdformat", "--version").and_raise(Errno::ENOENT)
    expect(generate.formatted).to be(false)
  end

  it "fails when mdformat runs and fails" do
    mdformat_version("mdformat 0.7.22 (mdformat-gfm 1.0.0)")
    allow(Open3).to receive(:capture2e).with("mdformat", "--wrap", "keep", any_args).and_return(["Error: bad page", status(false, 2)])
    expect { generate }.to raise_error(Github::Wiki::Pub::Error, "mdformat failed (2): Error: bad page")
  end

  it "refuses two pages that would share a file name" do
    File.write(File.join(root, "docs/wiki.yml"), <<~YAML)
      project: { name: w, repo: "https://github.com/a/w" }
      pages: [{ title: "A b" }, { title: "A-b" }]
    YAML
    expect { Github::Wiki::Pub::Site.generate(root:, format: false) }.to raise_error(Github::Wiki::Pub::Error, "two pages share a file name: A-b")
  end

  it "says nothing about formatting when it was not asked for" do
    expect(Github::Wiki::Pub::Site.generate(root:, format: false).formatted).to be_nil
  end
end
