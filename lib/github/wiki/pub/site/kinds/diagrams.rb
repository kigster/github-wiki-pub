# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        module Kinds
          # `diagrams:` — Mermaid files, one child page each, grouped by name.
          #
          #   diagrams:
          #     glob: docs/architecture/openlanes-*.md     # files holding the diagrams
          #     names: [Plans, Lifecycle]                   # which ones this group shows
          #     prefix: "OpenLanes::"                       # stripped from each H1 to get its name
          #     doc_comment: [lib/openlanes/{snake}.rb]     # where the Ruby doc comment lives
          #     source_files: "lib/openlanes/{snake}/**/*.rb"
          #     compare: { dir: docs/architecture/before, label: Before the 4.0 refactor }
          #
          # A diagram's name is its file's H1 minus the prefix, never its file
          # name: `openlanes-cli.md` holds `OpenLanes::CLI`.
          class Diagrams < Base
            Diagram = Data.define(:title, :name, :file)

            # Names found in a glob that no group lists, and names listed that
            # no file holds.
            #
            # @param site [Builder]
            # @return [Array<Array(String, String)>] drift rows
            def self.drift(site)
              groups = site.config.pages.filter_map { |p| p["diagrams"] }.group_by { |d| d["glob"] }
              groups.flat_map do |glob, specs|
                found = new(site).all(specs.first).map(&:name)
                listed = specs.flat_map { |s| Array(s["names"]) }
                ignored = specs.flat_map { |s| Array(s["ignore"]) }
                unlisted = specs.any? { |s| s["names"] } ? found - listed - ignored : []
                unlisted.map { |n| ["Every diagram has a group", "⚠️ `#{n}` in `#{glob}` is listed by no group, so it has no page."] } +
                  (listed - found).map { |n| ["Every listed diagram exists", "❌ `#{n}` is listed, and no file in `#{glob}` holds it."] }
              end
            end

            def register(cfg)
              selected(cfg.fetch("diagrams")).each { |d| @site.links.file_pages[d.file] = d.title }
            end

            def call(cfg)
              spec = cfg.fetch("diagrams")
              glob(spec.fetch("glob"), cfg, "diagrams")
              rows = selected(spec).map do |d|
                @site.later { diagram_page(d, spec, parent: cfg["title"]) }
                [@site.page_link(d.title, label: "`#{d.title}`"), Markdown.summary(doc_comment(d, spec)&.last.to_s)]
              end
              Markdown.table(%w[Name Summary], rows)
            end

            # @return [Array<Diagram>] every diagram file the glob matches, the
            #   first of any two that share a title (one page per title)
            def all(spec)
              @site.repo.glob(spec.fetch("glob")).filter_map do |file|
                title = @site.doc(file).title or next
                Diagram.new(title:, name: title.delete_prefix(spec.fetch("prefix", "")), file:)
              end.uniq(&:title)
            end

            private

            def selected(spec)
              found = all(spec)
              return found unless spec["names"]

              spec["names"].filter_map { |n| found.find { |d| d.name == n } }
            end

            def diagram_page(diagram, spec, parent:)
              comment = doc_comment(diagram, spec)
              purpose = comment && Markdown.summary(comment.last, limit: 200).gsub("\\|", "|")
              @site.page(diagram.title, parent:, purpose:) do
                [about(diagram, comment), diagram_section(diagram), compare(diagram, spec), files(diagram, spec)].join
              end
            end

            def about(diagram, comment)
              return "" unless comment

              path, text = comment
              "## What it says about itself\n\n#{Markdown.quote(text)}\n\n<sub>The doc comment on " \
                "`#{diagram.title}` in #{@site.source(@site.cite(path))}.</sub>\n\n"
            end

            def diagram_section(diagram)
              "## Diagram\n\nRead from #{@site.source(@site.cite(diagram.file))}.\n\n#{mermaid(diagram.file)}\n\n"
            end

            def compare(diagram, spec)
              dir = spec.dig("compare", "dir") or return ""
              before = File.join(dir, File.basename(diagram.file))
              return "" unless @site.repo.file?(before)

              "<details>\n<summary>#{spec.dig('compare', 'label') || 'Before'}</summary>\n\n" \
                "Read from #{@site.source(@site.cite(before))}.\n\n#{mermaid(before)}\n\n</details>\n\n"
            end

            def files(diagram, spec)
              pattern = spec["source_files"] or return ""
              list = @site.repo.glob(expand(pattern, diagram))
              list.empty? ? "" : "## Source files\n\n#{list.map { |f| "- #{@site.source(f)}" }.join("\n")}\n"
            end

            def mermaid(file) = Markdown.strip_comments(@site.doc(file).body).sub(/\n- \[.*\z/m, "")

            # The comment block above `module Name` or `class Name` in the
            # first candidate file that exists.
            #
            # @return [Array(String, String), nil] path and comment text
            def doc_comment(diagram, spec)
              last = diagram.name.split("::").last
              Array(spec["doc_comment"]).each do |pattern|
                path = expand(pattern, diagram)
                lines = @site.repo.lines(path)
                index = lines.index { |l| l.match?(/^\s*(module|class)\s+#{Regexp.escape(last)}\b/) } or next
                text = comment_above(lines, index)
                return [path, text] unless text.empty?
              end
              nil
            end

            def comment_above(lines, index)
              block = []
              (index - 1).downto(0) do |i|
                break unless lines[i].match?(/^\s*#/)

                block.unshift(lines[i].sub(/^\s*#\s?/, "").rstrip)
              end
              block.join("\n").strip
            end

            def expand(pattern, diagram)
              pattern.gsub("{snake}", Markdown.snake(diagram.name)).gsub("{name}", diagram.name)
            end
          end
        end
      end
    end
  end
end
