# frozen_string_literal: true

require "json"

module Github
  module Wiki
    module Pub
      module Discovery
        # The first docs/wiki.yml, as text: comments matter here, because they
        # tell the human where each guess came from and why a cluster was left
        # out. A YAML dump would lose them.
        class Draft
          SKIPPED_ROOT_FILES = %w[README.md CHANGELOG.md LICENSE.md CODE_OF_CONDUCT.md].freeze
          # Frontmatter keys that make poor columns.
          DULL_KEYS = %w[title date tags].freeze

          # @param repo [Site::Repo]
          # @param identity [Identity]
          # @param clusters [Array<Clusters::Cluster>]
          # @param ref [String]
          # @param out [String]
          def initialize(repo:, identity:, clusters:, ref:, out:)
            @repo = repo
            @id = identity
            @clusters = clusters
            @ref = ref
            @out = out
          end

          # @return [String] the YAML
          def call
            [header, project, "", "pages:", overview, root_pages, cluster_pages, development, drift_page, skipped,
             drift].flatten.compact.join("\n") << "\n"
          end

          private

          def q(text) = text.to_s.to_json

          def header
            <<~YAML.chomp
              # Wiki layout for #{@id.title.value}, drafted by `gwp wiki init` from what the repository holds.
              # Each guess names its source. Rename, regroup and reorder pages freely, then run
              #   gwp wiki generate     # writes #{@out}/
              #   gwp wiki check        # exits 1 when #{@out}/ is stale
              # The page types are described at https://github.com/kigster/github-wiki-pub#wiki-config
            YAML
          end

          def project
            <<~YAML.chomp

              project:
                name: #{q(@id.name.value)}   # from #{@id.name.source}
                title: #{q(@id.title.value)}   # from #{@id.title.source}
                tagline: #{q(@id.tagline.value)}   # from #{@id.tagline.source}
                repo: #{q(@id.repo_url.value)}   # from #{@id.repo_url.source}
                ref: #{q(@ref)}
                out: #{q(@out)}
            YAML
          end

          def overview
            readme = @repo.glob("README*").first or return nil
            doc = Site::Document.new(@repo.read(readme), readme)
            lines = ["  - title: Overview", "    purpose: #{q("What #{@id.title.value} is, from its README.")}", "    from:"]
            lines << "      - { file: #{q(readme)}, preamble: true }" unless doc.preamble.empty?
            doc.headings.select { |(l, _t, _i)| l == 2 }.each do |(_l, title, _i)|
              lines << "      - { file: #{q(readme)}, section: #{q(title)} }"
            end
            lines.size > 3 ? lines : nil
          end

          # Top-level documents other than the README stand as pages of their own.
          def root_pages
            (@repo.glob("*.md") - SKIPPED_ROOT_FILES).reject { |f| f.start_with?("README") }.map do |file|
              title = Site::Document.new(@repo.read(file), file).title || Site::Markdown.titleize(File.basename(file, ".md"))
              "  - title: #{q(title)}\n    from:\n      - { file: #{q(file)}, whole: true }"
            end
          end

          def cluster_pages = @clusters.reject(&:skip).map { |c| page(c).join("\n") }

          def skipped
            list = @clusters.select(&:skip)
            return nil if list.empty?

            ["", "  # Left out, each with its reason. Uncomment one to put it back.", *collapse(list)]
          end

          # Many clusters under one tooling directory (.plans/, evals/) are one
          # decision, so they get one line instead of an entry each.
          def collapse(list)
            list.group_by { |c| root_of(c) }.map do |root, group|
              next commented(page(group.first, note: group.first.skip)) if group.size == 1

              "  # #{root}/: #{group.sum(&:size)} documents in #{group.size} folders, left out: #{group.first.skip}"
            end
          end

          # The path up to and including the segment that got a cluster
          # skipped; the cluster's own directory for any other reason.
          def root_of(cluster)
            segments = cluster.dir.split("/")
            index = segments.index { |s| (Clusters::NOISE + Clusters::FROZEN).include?(s) }
            index ? segments[0..index].join("/") : cluster.dir
          end

          def commented(lines) = lines.map { |l| "  # #{l.delete_prefix('  ')}" }.join("\n")

          def page(cluster, note: nil)
            title = Site::Markdown.titleize(cluster.dir.split("/").last)
            lines = ["  - title: #{q(title)}#{"   # #{note}" if note}",
                     "    purpose: #{q("#{cluster.size} documents from #{cluster.dir}/.")}"]
            lines + body(cluster)
          end

          def body(cluster)
            glob = cluster.files.all? { |f| File.dirname(f) == cluster.dir } ? "#{cluster.dir}/*.md" : "#{cluster.dir}/**/*.md"
            case cluster.kind
            when "frontmatter_table" then ["    frontmatter_table:", "      glob: #{q(glob)}", "      columns: #{columns(cluster).to_json}"]
            when "diagrams" then ["    diagrams:", "      glob: #{q(glob)}"]
            else collection(cluster, glob)
            end
          end

          # A recursive glob leaves out the clusters nested under it, which
          # have pages of their own.
          def collection(cluster, glob)
            nested = @clusters.map(&:dir).select { |d| d.start_with?("#{cluster.dir}/") }
            return ["    collection: { glob: #{q(glob)} }"] if nested.empty? || !glob.include?("**")

            ["    collection:", "      glob: #{q(glob)}", "      exclude: #{nested.map { |d| "#{d}/**/*.md" }.to_json}"]
          end

          # The frontmatter keys most files share, as table columns.
          def columns(cluster)
            keys = cluster.files.flat_map { |f| Site::Document.new(@repo.read(f), f).frontmatter&.keys.to_a }
            picked = keys.tally.sort_by { |k, n| [-n, k] }.map(&:first).reject { |k| (DULL_KEYS + ["name"]).include?(k) }.first(4)
            [{ "key" => "name", "as" => "link" }] + picked.map { |k| k == "description" ? { "key" => k, "as" => "summary" } : k }
          end

          def development
            just = [%w[justfile Justfile .justfile].find { |f| @repo.file?(f) }].compact
            ci = @repo.glob("{.circleci/config.yml,.github/workflows/*.yml,.github/workflows/*.yaml}")
            return nil if just.empty? && ci.empty?

            lines = ["  - title: Development", "    purpose: #{q('How to build, test and release it.')}"]
            lines << "    justfile: #{just.to_json}" unless just.empty?
            lines << "    ci: #{ci.to_json}" unless ci.empty?
            lines.join("\n")
          end

          def drift_page
            "  - title: Documentation Drift\n    purpose: #{q('What the repository holds that the wiki does not show.')}\n    drift: true"
          end

          def drift
            <<~YAML.chomp

              drift:
                uncovered: "docs/**/*.md"
                exempt: []
            YAML
          end
        end
      end
    end
  end
end
