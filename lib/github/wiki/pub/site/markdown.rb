# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # Small, pure transformations over markdown text.
        module Markdown
          module_function

          # The fence state after a fence line: an opening fence opens, and
          # only a fence of the same character closes it.
          #
          # @param open [String, nil] the character of the open fence, if any
          # @param char [String] "`" or "~"
          # @return [String, nil]
          def toggle_fence(open, char)
            return char if open.nil?

            open == char ? nil : open
          end

          # Shift every ATX heading outside fenced code by +by+ levels
          # (negative promotes), clamped to 1..6.
          #
          # @param text [String]
          # @param by [Integer]
          # @return [String]
          def shift_headings(text, by:)
            return text if by.zero?

            fence = nil
            text.lines.map do |line|
              if (m = line.match(/\A\s{0,3}(`{3,}|~{3,})/))
                fence = toggle_fence(fence, m[1][0])
                next line
              end
              h = !fence && line.match(/\A(\#{1,6})(\s+.*)\z/m)
              h ? "#{'#' * (h[1].length + by).clamp(1, 6)}#{h[2]}" : line
            end.join
          end

          # Drop HTML comments: a source's own "generated, do not edit" banner
          # is wrong on the wiki page that quotes it.
          def strip_comments(text) = text.to_s.gsub(/<!--.*?-->[ \t]*\n?/m, "")

          # Prose collapsed into one table cell: whole sentences up to a
          # readable length, joining sentences shorter than +floor+.
          #
          # @return [String]
          def summary(text, limit: 240, floor: 60)
            flat = text.to_s.gsub(/\s+/, " ").strip
            out = +""
            flat.scan(/.*?\.(?=\s|\z)|.+\z/) do |sentence|
              out << sentence
              break if out.length >= floor
            end
            out = flat if out.strip.empty?
            out = "#{out[0, limit].rstrip}…" if out.length > limit
            cell(out)
          end

          # @return [String] text safe inside a table cell
          def cell(text) = text.to_s.gsub(/\s+/, " ").strip.gsub("|", "\\|")

          # @param headers [Array<String>]
          # @param rows [Array<Array<#to_s>>]
          # @return [String] a GFM table, or a line saying there was nothing
          def table(headers, rows)
            return "_None found._\n" if rows.empty?

            out = "| #{headers.join(' | ')} |\n| #{(['---'] * headers.size).join(' | ')} |\n"
            rows.each { |row| out << "| #{row.map { |c| c.to_s.empty? ? '—' : c }.join(' | ')} |\n" }
            out
          end

          # @return [String] +text+ as a blockquote
          def quote(text) = text.to_s.lines.map { |l| l.strip.empty? ? ">\n" : "> #{l}" }.join

          # @return [String] "Foo Bar" for "foo-bar" or "foo_bar"
          def titleize(name) = name.to_s.split(/[-_\s]+/).map(&:capitalize).join(" ")

          # @return [String] "label_sync" for "LabelSync", "widget/core" for "Widget::Core"
          def snake(name) = name.to_s.gsub("::", "/").gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2').tr("-", "_").downcase
        end
      end
    end
  end
end
