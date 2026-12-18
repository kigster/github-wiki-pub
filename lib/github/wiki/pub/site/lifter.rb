# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # Copies one `from:` entry's section out of a document, re-levelled to
        # sit under the page's own headings, with a footnote naming its source.
        class Lifter
          # @param site [Builder]
          def initialize(site) = @site = site

          # @param entry [Hash] {section|preamble|whole, heading, title}
          # @param document [Document]
          # @param label [String] markdown naming the source, for the footnote
          # @param level [Integer] the level the lifted heading takes
          # @return [String]
          def lift(entry, document, label:, level: 2)
            heading, body = entry["section"] ? section(entry, document, level) : block(entry, document, level)
            return missing(label, entry) if body.nil?

            out = +""
            out << "#{'#' * level} #{heading}\n\n" if heading
            out << "#{@site.links.rewrite(body, document.path)}\n\n<sub>Lifted verbatim from #{label}.</sub>\n"
          end

          private

          # A named section. Its heading is kept, renamed by `title:`, unless
          # `heading: false`, when the body is promoted so its first
          # sub-heading sits at +level+.
          def section(entry, document, level)
            found = document.find(entry["section"]) or return [nil, nil]
            source_level, title, = found
            keep = entry.fetch("heading", true)
            shift = keep ? level - source_level : level - source_level - 1
            body = Markdown.shift_headings(Markdown.strip_comments(document.section(entry["section"])), by: shift)
            [keep ? entry["title"] || title : nil, body]
          end

          # A document's preamble or whole body. Its H2s become +level+ when
          # it has no title of its own, one deeper when it does.
          def block(entry, document, level)
            text = Markdown.strip_comments(entry["whole"] ? document.body : document.preamble)
            return [nil, nil] if text.strip.empty?

            heading = entry["title"]
            [heading, Markdown.shift_headings(text, by: heading ? level - 1 : level - 2)]
          end

          def missing(label, entry)
            what = entry["section"] || (entry["whole"] ? "a body after its H1" : "a preamble before its first H2")
            @site.problem("#{label} has no #{entry['section'] ? "section titled `#{what}`" : what}")
            "> [!WARNING]\n> Expected `#{what}` in #{label} and did not find it: the source has been " \
              "restructured. Fix the entry in `#{@site.config.path}`.\n"
          end
        end
      end
    end
  end
end
