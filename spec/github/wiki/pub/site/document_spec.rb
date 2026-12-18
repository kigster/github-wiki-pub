# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Document do
  def doc(text) = described_class.new(text, "x.md")

  it "reads no frontmatter from a document without one, or with a broken one", :aggregate_failures do
    expect(doc("# A\n").frontmatter).to be_nil
    expect(doc("---\n- a\n---\n").frontmatter).to be_nil
    expect(doc("---\na: [\n---\n").frontmatter).to be_nil
    expect([doc("# A\n").frontmatter_error, doc("---\n- a\n---\n").frontmatter_error]).to eq([nil, "it is not a mapping"])
    expect(doc("---\na: [\n---\n").frontmatter_error).to start_with("(<unknown>): did not find expected")
  end

  it "has an empty preamble and body without an H1", :aggregate_failures do
    d = doc("text\n\n## B\n\nb\n")
    expect([d.title, d.preamble, d.empty?]).to eq([nil, "text", false])
    expect(d.section("Nope")).to be_nil
    expect(doc(nil)).to be_empty
  end
end
