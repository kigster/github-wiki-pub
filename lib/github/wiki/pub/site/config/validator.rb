# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        class Config
          # Every structural mistake in a wiki config, found before a page is
          # built. A typo must fail loudly: `page:` for `pages:` would
          # otherwise build no pages, and the next run would delete them all.
          class Validator
            # Top-level key => the type its value must have.
            TOP = { "project" => Hash, "home" => Hash, "sidebar" => Hash, "footer" => String,
                    "renderers" => String, "drift" => Hash, "pages" => Array }.freeze
            PROJECT = %w[name title tagline repo ref out allow_commands].freeze
            HOME = %w[intro from].freeze
            SIDEBAR = %w[depth].freeze
            DRIFT = %w[uncovered exempt].freeze
            # The keys a page may carry. The content keys are the page types.
            PAGE = %w[title parent purpose intro sidebar from collection frontmatter_table diagrams
                      justfile ci renderer drift].freeze
            ENTRY = %w[file command section preamble whole heading title].freeze
            # Page type => [the keys it may carry, groups of keys it needs one of each].
            KINDS = {
              "collection" => [%w[glob files exclude], [%w[glob files]]],
              "frontmatter_table" => [%w[glob columns], [%w[glob], %w[columns]]],
              "diagrams" => [%w[glob names prefix doc_comment source_files compare ignore], [%w[glob]]]
            }.freeze
            NAMES = { Hash => "a mapping", Array => "a list", String => "a string" }.freeze

            # @param data [Hash] the parsed config
            def initialize(data) = @data = data

            # @return [Array<String>] one line per problem, empty when valid
            def problems
              out = top_problems
              out.concat(project_problems) if @data["project"].is_a?(Hash)
              out.concat(section_problems)
              out.concat(page_problems) if @data["pages"].is_a?(Array)
              out
            end

            private

            def top_problems
              out = unknown(@data, TOP.keys, "the config")
              TOP.each { |key, type| out << "#{key} must be #{NAMES[type]}" if @data.key?(key) && !@data[key].is_a?(type) }
              out << "project is required" unless @data.key?("project")
              out << "pages is required, and must list at least one page" if Array(@data["pages"]).empty?
              out
            end

            def project_problems
              project = @data["project"]
              out = unknown(project, PROJECT, "project")
              out.concat(%w[name repo].filter_map { |k| "project.#{k} is required" if project[k].to_s.strip.empty? })
              (PROJECT - ["allow_commands"]).each do |key|
                out << "project.#{key} must be a string" if project.key?(key) && !project[key].is_a?(String)
              end
              unless [nil, true, false].include?(project["allow_commands"])
                out << "project.allow_commands must be true or false, not #{project['allow_commands'].inspect}"
              end
              out << "project.repo is still init's placeholder: set it to the repository's URL" if placeholder?(project)
              out
            end

            # `gwp wiki init` writes github.com/OWNER/<name> when it finds no URL.
            def placeholder?(project) = project["repo"].to_s.match?(%r{github\.com/OWNER/}i)

            def section_problems
              out = []
              home, sidebar, drift = @data.values_at("home", "sidebar", "drift")
              out.concat(unknown(home, HOME, "home") + entry_problems(home, "home")) if home.is_a?(Hash)
              out.concat(unknown(sidebar, SIDEBAR, "sidebar")) if sidebar.is_a?(Hash)
              out << "sidebar.depth must be a whole number" if sidebar.is_a?(Hash) && sidebar.key?("depth") && !sidebar["depth"].is_a?(Integer)
              out.concat(unknown(drift, DRIFT, "drift")) if drift.is_a?(Hash)
              out
            end

            def page_problems
              pages = @data["pages"]
              titles = pages.map { |p| p.is_a?(Hash) ? p["title"] : nil }
              out = titles.tally.select { |t, n| t && n > 1 }.map { |t, _| "two pages are titled #{t.inspect}" }
              pages.each_with_index { |page, i| out.concat(problems_in(page, i, titles)) }
              out + cycle_problems(pages)
            end

            def problems_in(page, index, titles)
              return ["pages[#{index}] must be a mapping"] unless page.is_a?(Hash)

              where = page["title"] ? "page #{page['title'].inspect}" : "pages[#{index}]"
              out = []
              out << "#{where} has no title" if page["title"].to_s.strip.empty?
              (page.keys - PAGE).each { |k| out << "#{where} has an unknown key #{k.inspect}" }
              if page["parent"] && !titles.include?(page["parent"])
                out << "#{where} names a parent #{page['parent'].inspect} that no page has as its title"
              end
              out + kind_problems(page, where) + entry_problems(page, where)
            end

            def kind_problems(page, where)
              out = KINDS.flat_map do |kind, (allowed, needs)|
                next [] unless page.key?(kind)
                next ["#{where} #{kind} must be a mapping"] unless page[kind].is_a?(Hash)

                spec = page[kind]
                list = unknown(spec, allowed, "#{where} #{kind}")
                needs.each { |any| list << "#{where} #{kind} needs #{any.join(' or ')}" unless spec.keys.intersect?(any) }
                list
              end
              %w[justfile ci].each do |kind|
                next unless page.key?(kind)

                out << "#{where} #{kind} must be a path or a list of paths" unless Array(page[kind]).all?(String) && page[kind]
              end
              out << "#{where} from must be a list" if page.key?("from") && !page["from"].is_a?(Array)
              out
            end

            def entry_problems(section, where)
              return [] unless section["from"].is_a?(Array)

              section["from"].each_with_index.flat_map do |entry, i|
                next ["#{where} from[#{i}] must be a mapping"] unless entry.is_a?(Hash)

                out = (entry.keys - ENTRY).map { |k| "#{where} from[#{i}] has an unknown key #{k.inspect}" }
                out << "#{where} from[#{i}] needs a file or a command" unless entry["file"] || entry["command"]
                unless entry["section"] || entry["preamble"] || entry["whole"]
                  out << "#{where} from[#{i}] needs section, preamble or whole"
                end
                out
              end
            end

            # A page whose parents loop never reaches a top-level page, so it
            # would vanish from Home and the sidebar without a word.
            def cycle_problems(pages)
              parents = pages.grep(Hash).to_h { |p| [p["title"], p["parent"]] }
              parents.keys.filter_map do |title|
                chain = [title]
                chain << parents[chain.last] while parents[chain.last] && !chain.include?(parents[chain.last])
                next unless parents[chain.last] && chain.include?(parents[chain.last])

                "page #{title.inspect} never reaches a top-level page: #{(chain + [parents[chain.last]]).join(' → ')}"
              end
            end

            def unknown(hash, allowed, where)
              (hash.keys - allowed).map do |key|
                "#{where} has an unknown key #{key.inspect} (allowed: #{allowed.join(', ')})"
              end
            end
          end
        end
      end
    end
  end
end
