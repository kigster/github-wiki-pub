# frozen_string_literal: true

require "uri"

module Github
  module Wiki
    module Pub
      module Site
        # Every URL a page contains: links into the repository, links between
        # wiki pages, and the rewriting of links in markdown lifted from a file.
        class Links
          # A link, whose label may itself hold code as in [`x.md`](x.md) and
          # whose target may carry a title as in [x](x.md "X"), or a bare code
          # span. The leftmost match wins, so a code span such as `[text](A)`
          # is matched as code first and left alone: it is an example of link
          # syntax, not a link.
          LINK_OR_CODE = /(!?)\[((?:[^\]`]|`[^`]*`)*)\]\(([^)\s]+)((?:\s+(?:"[^"]*"|'[^']*'))?)\)|`[^`]*`/
          # A reference definition, `[name]: target "title"`, on a line of its own.
          REFERENCE = /\A(\s{0,3}\[[^\]]+\]:[ \t]*)(<?)([^\s<>]+)(>?)(.*)\z/m
          EXTERNAL = %r{\A(?:[a-z][a-z0-9+.-]*:|#|//)}i

          # @return [Hash{String => String}] repo path => title of the wiki page
          #   that holds the whole file
          attr_reader :file_pages

          # @param repo [Repo]
          # @param base [String] the repository's https URL
          # @param ref [String] the git ref source links point at
          # @param style [String] "repo" for .md links, "wiki" for extension-less
          # @param report [#call] receives a message for each broken link
          def initialize(repo:, base:, ref:, style:, report:)
            @repo = repo
            @base = base
            @ref = ref
            @style = style
            @report = report
            @file_pages = {}
          end

          def blob = "#{@base}/blob/#{@ref}"
          def raw = "#{@base}/raw/#{@ref}"

          # @param path [String] a repo-relative path
          # @return [String] the path percent-encoded segment by segment
          def encode(path) = path.split("/").map { |s| URI.encode_www_form_component(s).gsub("+", "%20") }.join("/")

          # A markdown link to a file in the repository. Absolute, because the
          # wiki is a separate repository and a relative path cannot resolve.
          #
          # @return [String]
          def source(path, label: nil)
            @report.call("linked path does not exist: #{path}") unless @repo.exist?(path)
            "[`#{label || path}`](#{blob}/#{encode(path)})"
          end

          # @return [String] the href of a wiki page
          def href(title, anchor: nil)
            slug = Page.slug(title)
            "#{@style == 'wiki' ? slug : "#{slug}.md"}#{"##{anchor}" if anchor}"
          end

          # @return [String] a markdown link to a wiki page
          def page(title, label: nil, anchor: nil) = "[#{label || title}](#{href(title, anchor:)})"

          # Rewrite the links in markdown lifted from +from_path+. A relative
          # path resolves against the source file's own directory, since that
          # is what it was written against.
          #
          # @param text [String]
          # @param from_path [String] repo-relative path of the source
          # @return [String]
          def rewrite(text, from_path)
            fence = nil
            text.to_s.lines.map do |line|
              if (m = line.match(/\A\s{0,3}(`{3,}|~{3,})/))
                fence = Markdown.toggle_fence(fence, m[1][0])
                next line
              end
              fence ? line : rewrite_line(line, from_path)
            end.join
          end

          private

          def rewrite_line(line, from_path)
            dir = File.dirname(from_path)
            if (ref = line.match(REFERENCE)) && !ref[3].match?(EXTERNAL)
              return "#{ref[1]}#{ref[2]}#{resolve(ref[3], dir, image: false, from: from_path)}#{ref[4]}#{ref[5]}"
            end

            line.gsub(LINK_OR_CODE) do
              match = Regexp.last_match
              next match[0] if match[0].start_with?("`")

              bang, label, target, title = match.captures
              next match[0] if target.match?(EXTERNAL)

              "#{bang}[#{label}](#{resolve(target, dir, image: !bang.empty?, from: from_path)}#{title})"
            end
          end

          def resolve(target, dir, image:, from:)
            path, anchor = target.split("#", 2)
            resolved = File.expand_path(decode(path), "/#{dir}").delete_prefix("/")
            @report.call("linked path does not exist: #{resolved} (linked from #{from})") unless @repo.exist?(resolved)
            return "#{raw}/#{encode(resolved)}" if image
            return href(@file_pages[resolved], anchor:) if @file_pages[resolved]

            "#{blob}/#{encode(resolved)}#{"##{anchor}" if anchor}"
          end

          # A link target cannot hold a space, so a file name with one is
          # written `My%20Guide.md`: it names `My Guide.md`, which #encode
          # writes back once. A `+` stays a plus; a malformed escape is taken
          # literally.
          def decode(path)
            URI.decode_uri_component(path)
          rescue ArgumentError
            path
          end
        end
      end
    end
  end
end
