# frozen_string_literal: true

require "date"

module Github
  module Wiki
    module Pub
      module Site
        # One markdown document, addressed by its headings. Lifting a named
        # section keeps the wiki honest: edit the source and the wiki follows.
        class Document
          attr_reader :path, :text

          # @param text [String, nil]
          # @param path [String] where the text came from, for messages and links
          def initialize(text, path)
            @text = text.to_s
            @path = path
          end

          def empty? = @text.strip.empty?

          # Headings outside fenced code. A shell comment such as `# install`
          # inside a fence is not a heading, and taking it for one would cut a
          # lifted section short at that line.
          #
          # @return [Array<Array(Integer, String, Integer)>] level, title, line index
          def headings
            @headings ||= begin
              fence = nil
              lines.each_with_index.filter_map do |line, i|
                if (m = line.match(/\A\s{0,3}(`{3,}|~{3,})/))
                  fence = Markdown.toggle_fence(fence, m[1][0])
                  next
                end
                next if fence
                next unless (h = line.match(/\A(\#{1,6})\s+(.*?)\s*\z/))

                [h[1].length, h[2], i]
              end
            end
          end

          # @return [String, nil] the first H1's title
          def title = headings.find { |(level, _t, _i)| level == 1 }&.at(1)

          # @param title [String] an exact heading title
          # @return [Array(Integer, String, Integer), nil]
          def find(title) = headings.find { |(_l, t, _i)| t == title }

          # The body under the heading titled +title+, up to the next heading
          # of the same or a higher level.
          #
          # @return [String, nil]
          def section(title)
            found = find(title) or return nil
            level, _t, index = found
            stop = headings.find { |(l, _t2, i)| i > index && l <= level }&.at(2) || lines.length
            lines[(index + 1)...stop].join.strip
          end

          # The text between the H1 and the first H2: a document's own
          # introduction, which has no heading to lift it by.
          #
          # @return [String]
          def preamble
            start = after_title
            stop = headings.find { |(l, _t, i)| i >= start && l <= 2 }&.at(2) || lines.length
            lines[start...stop].join.strip
          end

          # Everything after the H1.
          #
          # @return [String]
          def body = lines[after_title..].to_a.join.strip

          # The YAML frontmatter, when the document opens with one that parses
          # to a mapping.
          #
          # @return [Hash, nil]
          def frontmatter = parsed_frontmatter.first

          # @return [String, nil] why the frontmatter the document opens with
          #   could not be read; nil when it has none, or it reads
          def frontmatter_error = parsed_frontmatter.last

          private

          # @return [Array(Hash, nil), Array(nil, String), Array(nil, nil)]
          def parsed_frontmatter
            @parsed_frontmatter ||= begin
              yaml = @text[/\A---\r?\n(.*?)\r?\n---\s*$/m, 1]
              yaml ? parse_frontmatter(yaml) : [nil, nil]
            end
          end

          def parse_frontmatter(yaml)
            data = YAML.safe_load(yaml, permitted_classes: [Date, Time], aliases: true)
            data.is_a?(Hash) ? [data, nil] : [nil, "it is not a mapping"]
          rescue Psych::Exception => e
            [nil, e.message]
          end

          def lines = @lines ||= @text.lines

          def after_title = (headings.find { |(l, _t, _i)| l == 1 }&.at(2) || -1) + 1
        end
      end
    end
  end
end
