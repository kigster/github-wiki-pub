# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Kinds do
  include_context "with a sample repo"

  let(:files) do
    {
      "agents/broken.md" => "---\ndescription: Does gamma: badly: here\n---\n# Broken\n",
      "docs/empty.md" => "# Empty\n",
      "agents/crlf.md" => "---\r\nname: crlf\r\ndescription: Windows.\r\n---\r\n# CRLF\r\n",
      "docs/wiki.yml" => <<~YAML
        project: { name: w, repo: "https://github.com/a/w" }
        pages:
          - title: Typos
            collection: { glob: "doc/decisions/*.md" }
            frontmatter_table: { glob: "agent/*.md", columns: [name] }
            diagrams: { glob: "docs/arch/*.md" }
            ci: [".circle/config.yml"]
          - title: Empty
            from: [{ file: docs/empty.md, whole: true }, { file: docs/empty.md, preamble: true }]
          - title: Agents
            frontmatter_table: { glob: "agents/*.md", columns: [name, description] }
      YAML
    }
  end

  subject(:outcome) { Github::Wiki::Pub::Site.generate(root:, format: false) }

  it "reports every glob that matches no file, naming the page" do
    expect(outcome.problems).to include(
      'page "Typos": collection `doc/decisions/*.md` matches no file',
      'page "Typos": frontmatter_table `agent/*.md` matches no file',
      'page "Typos": diagrams `docs/arch/*.md` matches no file',
      'page "Typos": ci `.circle/config.yml` matches no file'
    )
  end

  it "says what a lifted file lacks" do
    expect(outcome.problems).to include(end_with("docs/empty.md) has no text after its H1"), end_with("docs/empty.md) has no text before its first H2"))
  end

  it "reports frontmatter it cannot read, and reads CRLF frontmatter", :aggregate_failures do
    expect(outcome.problems).to include(a_string_starting_with("agents/broken.md has invalid frontmatter: (<unknown>): mapping values are not allowed"))
    expect(File.read(File.join(root, "wiki", "Agents.md"))).to include("| crlf | Windows. |")
  end
end
