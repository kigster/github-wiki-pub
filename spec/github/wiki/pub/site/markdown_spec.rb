# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Markdown do
  it "shifts headings outside fences, clamped" do
    text = "# A\n~~~\n# code\n```\n# still code\n~~~\n###### F\n"
    expect(described_class.shift_headings(text, by: 1)).to eq("## A\n~~~\n# code\n```\n# still code\n~~~\n###### F\n")
  end

  it "leaves text alone when shifting by zero" do
    expect(described_class.shift_headings("# A\n", by: 0)).to eq("# A\n")
  end

  it "summarizes to whole sentences, then cuts long prose", :aggregate_failures do
    expect(described_class.summary("Short. Another sentence here that goes on. Third.", floor: 10)).to eq("Short. Another sentence here that goes on.")
    expect(described_class.summary("x" * 300, limit: 10)).to eq("xxxxxxxxxx…")
    expect(described_class.summary("   ")).to eq("")
  end

  it "renders an empty table as a note" do
    expect(described_class.table(%w[A], [])).to eq("_None found._\n")
  end

  it "quotes blank lines too" do
    expect(described_class.quote("a\n\nb")).to eq("> a\n>\n> b")
  end
end
