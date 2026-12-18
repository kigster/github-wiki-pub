# frozen_string_literal: true

require "yaml"

module Github
  module Wiki
    module Pub
      module Site
        # docs/wiki.yml, loaded and checked. Every structural mistake is
        # reported together, before a page is built, so a typo in a parent's
        # title fails loudly instead of orphaning a page.
        class Config
          DEFAULT_PATH = "docs/wiki.yml"

          # The keys a page may carry. The content keys are the page types.
          PAGE_KEYS = %w[title parent purpose intro sidebar from collection frontmatter_table diagrams
                         justfile ci renderer drift].freeze
          ENTRY_KEYS = %w[file command section preamble whole heading title].freeze
          DEFAULT_FOOTER = "Generated from [{title}]({repo}) by `gwp wiki generate` at the commit of " \
                           "{date}. Do not edit wiki pages by hand."

          attr_reader :path, :data

          # @param path [String] repo-relative path of the config
          # @param repo [Repo]
          # @return [Config]
          # @raise [Error] when the file is missing or invalid
          def self.load(path, repo)
            text = repo.read(path) or raise Error, "no wiki config at #{path}: run `gwp wiki init` first"
            data = YAML.safe_load(text)
            raise Error, "#{path} must be a YAML mapping" unless data.is_a?(Hash)

            new(data, path).tap(&:validate!)
          rescue Psych::SyntaxError => e
            raise Error, "#{path} is not valid YAML: #{e.message}"
          end

          # @param data [Hash]
          # @param path [String]
          def initialize(data, path)
            @data = data
            @path = path
          end

          def project = @data.fetch("project", {})
          def name = project.fetch("name")
          def title = project["title"] || Markdown.titleize(name)
          def tagline = project["tagline"].to_s.strip
          def repo_url = project.fetch("repo").delete_suffix("/").delete_suffix(".git")
          def ref = project.fetch("ref", "main")
          def out = project.fetch("out", "wiki")
          def allow_commands? = project["allow_commands"] == true
          def home = @data.fetch("home", {})
          def sidebar_depth = Integer(@data.dig("sidebar", "depth") || 3)
          def footer = @data.fetch("footer", DEFAULT_FOOTER)
          def renderers = @data["renderers"]
          def drift = @data.fetch("drift", {})

          # @return [Array<Hash>]
          def pages = @data.fetch("pages", [])

          # @raise [Error] listing every problem found
          def validate!
            problems = project_problems + page_problems
            return if problems.empty?

            raise Error, "#{path} is invalid:\n#{problems.map { |p| "  - #{p}" }.join("\n")}"
          end

          private

          def project_problems
            problems = %w[name repo].filter_map { |key| "project.#{key} is required" if project[key].to_s.strip.empty? }
            problems << "project.repo is still init's placeholder: set it to the repository's URL" if placeholder?
            problems
          end

          # `gwp wiki init` writes github.com/OWNER/<name> when it finds no URL.
          def placeholder? = project["repo"].to_s.match?(%r{github\.com/OWNER/}i)

          def page_problems
            return ["pages must be a list"] unless pages.is_a?(Array)

            titles = pages.map { |p| p.is_a?(Hash) ? p["title"] : nil }
            problems = titles.tally.select { |t, n| t && n > 1 }.map { |t, _| "two pages are titled #{t.inspect}" }
            pages.each_with_index { |page, i| problems.concat(problems_in(page, i, titles)) }
            problems
          end

          def problems_in(page, index, titles)
            return ["pages[#{index}] must be a mapping"] unless page.is_a?(Hash)

            where = page["title"] ? "page #{page['title'].inspect}" : "pages[#{index}]"
            problems = []
            problems << "#{where} has no title" if page["title"].to_s.strip.empty?
            (page.keys - PAGE_KEYS).each { |k| problems << "#{where} has an unknown key #{k.inspect}" }
            if page["parent"] && !titles.include?(page["parent"])
              problems << "#{where} names a parent #{page['parent'].inspect} that no page has as its title"
            end
            problems + entry_problems(page, where)
          end

          def entry_problems(page, where)
            Array(page["from"]).each_with_index.flat_map do |entry, i|
              next ["#{where} from[#{i}] must be a mapping"] unless entry.is_a?(Hash)

              out = (entry.keys - ENTRY_KEYS).map { |k| "#{where} from[#{i}] has an unknown key #{k.inspect}" }
              out << "#{where} from[#{i}] needs a file or a command" unless entry["file"] || entry["command"]
              unless entry["section"] || entry["preamble"] || entry["whole"]
                out << "#{where} from[#{i}] needs section, preamble or whole"
              end
              out
            end
          end
        end
      end
    end
  end
end
