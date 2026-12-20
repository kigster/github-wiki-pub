# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        module Kinds
          # `frontmatter_table: {glob:, columns:}` — a row per file, a column
          # per frontmatter key. A column is a key, or {key:, label:, as:} where
          # `as` is `code` (default for lists), `text`, `link` (to the file) or
          # `summary` (prose, shortened).
          class FrontmatterTable < Base
            def call(cfg)
              spec = cfg.fetch("frontmatter_table")
              columns = Array(spec.fetch("columns")).map { |c| c.is_a?(Hash) ? c : { "key" => c } }
              rows = glob(spec.fetch("glob"), cfg, "frontmatter_table").filter_map do |path|
                doc = @site.doc(path)
                @site.problem("#{path} has invalid frontmatter: #{doc.frontmatter_error}") if doc.frontmatter_error
                data = doc.frontmatter or next
                @site.cite(path)
                columns.map { |c| cell(data, c, path) }
              end
              headers = columns.map { |c| c["label"] || Markdown.titleize(c["key"]) }
              Markdown.table(headers, rows)
            end

            private

            def cell(data, column, path)
              value = data[column["key"]]
              case column["as"] || (value.is_a?(Array) ? "code" : "text")
              when "link" then "[`#{value || File.basename(path)}`](#{@site.links.blob}/#{@site.links.encode(path)})"
              when "code" then Array(value).map { |v| "`#{v}`" }.join(", ")
              when "summary" then Markdown.summary(value)
              else Markdown.cell(Array(value).join(", "))
              end
            end
          end
        end
      end
    end
  end
end
