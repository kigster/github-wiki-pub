# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Commands do
  subject(:commands) { described_class.new(root: Dir.pwd, allowed: true) }

  it "returns a command's output as a document, run once", :aggregate_failures do
    doc = commands.document("ruby -e 'puts %(# Out\\n\\n## Part\\n\\nbody)'")
    expect(doc.section("Part")).to eq("body")
    expect(doc.path).to eq("`ruby -e 'puts %(# Out\\n\\n## Part\\n\\nbody)'`")
    expect(commands.document("ruby -e 'puts %(# Out\\n\\n## Part\\n\\nbody)'")).to be(doc)
  end

  it "refuses to run anything unless allowed" do
    expect { described_class.new(root: Dir.pwd, allowed: false).document("true") }.to raise_error(/allow_commands is not true/)
  end

  it "reports a command that fails or cannot start", :aggregate_failures do
    # $stderr.puts, not warn: RUBYOPT=-W0 (set by .envrc) silences Kernel#warn.
    expect { commands.document("ruby -e '$stderr.puts %(nope); exit 3'") }.to raise_error(/failed \(3\): nope/)
    expect { commands.document("no-such-binary-gwp") }.to raise_error(/could not run/)
  end

  context "when a page lifts from a command" do
    include_context "with a sample repo"

    let(:files) do
      { "docs/wiki.yml" => <<~YAML }
        project: { name: w, repo: "https://github.com/a/w", allow_commands: true }
        pages:
          - title: Generated
            from: [{ command: "ruby -e 'puts %(# T\\n\\n## Rules\\n\\nSee [it](README.md).)'", section: Rules }]
      YAML
    end

    it "lifts the section and names the command" do
      page = File.read(Github::Wiki::Pub::Site.generate(root:, format: false).files.find { |f| f.end_with?("Generated.md") })
      expect(page).to include("## Rules\n\nSee [it](https://github.com/a/w/blob/main/README.md).", "Lifted verbatim from the output of `ruby -e")
    end
  end
end
