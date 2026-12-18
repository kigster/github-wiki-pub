# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        module Kinds
          # `justfile: [justfile, ...]` — every recipe, its parameters, its
          # aliases and the doc comment above it, a table per file.
          class Justfile < Base
            Recipe = Data.define(:name, :params, :doc, :aliases)

            def call(cfg)
              Array(cfg["justfile"]).map do |path|
                @site.cite(path)
                rows = recipes(path).map do |r|
                  ["`just #{r.name}`", r.params.empty? ? "" : "`#{r.params}`",
                   r.aliases.map { |a| "`#{a}`" }.join(", "), Markdown.cell(r.doc)]
                end
                "## #{@site.source(path)}\n\n#{Markdown.table(['Recipe', 'Parameters', 'Aliases', 'What it does'], rows)}"
              end.join("\n")
            end

            # @param path [String]
            # @return [Array<Recipe>] recipes in file order, private ones left out
            def recipes(path)
              lines = @site.repo.lines(path)
              aliases = lines.filter_map { |l| l.match(/^alias\s+(\S+)\s*:=\s*(\S+)/)&.captures }
                             .group_by(&:last).transform_values { |v| v.map(&:first) }
              lines.each_with_index.filter_map do |line, i|
                m = line.match(/^@?([A-Za-z0-9][\w-]*)((?:\s+[^:=]+?)?)\s*:(?!=)/) or next
                next if m[1] == "alias" || m[1].start_with?("_") || private?(lines, i)

                Recipe.new(name: m[1], params: m[2].strip, doc: doc(lines, i), aliases: aliases.fetch(m[1], []))
              end
            end

            private

            def private?(lines, index) = index.positive? && lines[index - 1].strip == "[private]"

            def doc(lines, index)
              block = []
              (index - 1).downto(0) do |i|
                line = lines[i].strip
                next if line.start_with?("[") && line.end_with?("]")
                break unless line.start_with?("#") && !line.start_with?("#!")

                block.unshift(line.sub(/^#\s?/, ""))
              end
              block.join(" ")
            end
          end
        end
      end
    end
  end
end
