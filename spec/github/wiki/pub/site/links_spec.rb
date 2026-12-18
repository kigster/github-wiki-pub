# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Links do
  include_context "with a sample repo"

  subject(:links) do
    described_class.new(repo: Github::Wiki::Pub::Site::Repo.new(root), base: "https://github.com/a/w", ref: "main",
                        style: "repo", report: ->(message) { problems << message })
  end

  let(:files) { { "docs/My Guide.md" => "# Mine\n", "docs/a+b.md" => "# Plus\n" } }
  let(:problems) { [] }

  describe "#rewrite" do
    it "resolves a percent-encoded path as the file it names, and encodes it once", :aggregate_failures do
      expect(links.rewrite("[spaced](My%20Guide.md#steps)\n", "docs/guide.md"))
        .to eq("[spaced](https://github.com/a/w/blob/main/docs/My%20Guide.md#steps)\n")
      expect(problems).to be_empty
    end

    it "keeps a plus a plus, and a malformed escape literal", :aggregate_failures do
      expect(links.rewrite("[p](a+b.md) [bad](x%zz.md)\n", "docs/guide.md"))
        .to eq("[p](https://github.com/a/w/blob/main/docs/a%2Bb.md) [bad](https://github.com/a/w/blob/main/docs/x%25zz.md)\n")
      expect(problems).to eq(["linked path does not exist: docs/x%zz.md (linked from docs/guide.md)"])
    end

    it "links a percent-encoded path to the wiki page that holds the file" do
      links.file_pages["docs/My Guide.md"] = "My Guide"
      expect(links.rewrite("[g](My%20Guide.md)\n", "docs/guide.md")).to eq("[g](My-Guide.md)\n")
    end

    it "rewrites a link with a title, keeping the title" do
      expect(links.rewrite(%([r](../README.md "The readme") and ![i](img/logo.png 'x')\n), "docs/guide.md"))
        .to eq(%([r](https://github.com/a/w/blob/main/README.md "The readme") and ![i](https://github.com/a/w/raw/main/docs/img/logo.png 'x')\n))
    end

    it "rewrites a reference definition, and leaves an external one alone", :aggregate_failures do
      text = "[readme]: ../README.md \"Readme\"\n  [spaced]: <My%20Guide.md>\n[web]: https://example.com/x.md\n"
      expect(links.rewrite(text, "docs/guide.md")).to eq(
        "[readme]: https://github.com/a/w/blob/main/README.md \"Readme\"\n  [spaced]: <https://github.com/a/w/blob/main/docs/My%20Guide.md>\n" \
        "[web]: https://example.com/x.md\n"
      )
      expect(problems).to be_empty
    end

    it "leaves external links, anchors and fenced code byte for byte", :aggregate_failures do
      text = <<~MD
        [web](https://example.com/x.md) [top](#top) [mail](mailto:a@example.com) [cdn](//cdn.example.com/x.md)
        ```md
        [inside](README.md)
        ```
        ~~~
        [tilde](README.md)
        ~~~
      MD
      expect(links.rewrite(text, "docs/guide.md")).to eq(text)
      expect(problems).to be_empty
    end
  end
end
