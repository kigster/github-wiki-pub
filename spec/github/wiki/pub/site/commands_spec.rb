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

    describe "the allow_commands gate, where the build wires it" do
      let(:sentinel) { File.join(root, "ran") }

      def config(allow)
        <<~YAML
          project: { name: w, repo: "https://github.com/a/w"#{", allow_commands: #{allow}" if allow} }
          pages:
            - title: Generated
              from: [{ command: "touch ran", whole: true }]
        YAML
      end

      def generate(allow)
        File.write(File.join(root, "docs/wiki.yml"), config(allow))
        Github::Wiki::Pub::Site.generate(root:, format: false)
      end

      it "runs nothing when the config does not allow it", :aggregate_failures do
        expect { generate(nil) }.to raise_error(Github::Wiki::Pub::Error, /`touch ran` would run, but project.allow_commands is not true/)
        expect(File).not_to exist(sentinel)
      end

      it "runs nothing for allow_commands: \"true\", a string", :aggregate_failures do
        expect { generate('"true"') }.to raise_error(Github::Wiki::Pub::Error, /allow_commands must be true or false/)
        expect(File).not_to exist(sentinel)
      end

      it "runs the command when it is allowed" do
        generate("true")
        expect(File).to exist(sentinel)
      end
    end

    it "lifts the section and names the command" do
      page = File.read(Github::Wiki::Pub::Site.generate(root:, format: false).files.find { |f| f.end_with?("Generated.md") })
      expect(page).to include("## Rules\n\nSee [it](https://github.com/a/w/blob/main/README.md).", "Lifted verbatim from the output of `ruby -e")
    end
  end
end
