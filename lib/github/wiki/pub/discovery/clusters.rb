# frozen_string_literal: true

require "open3"

module Github
  module Wiki
    module Pub
      module Discovery
        # Where a repository keeps its markdown, by directory, and what each
        # directory looks like it is for. Density is the signal: a folder of
        # forty decision records is documentation; one README in a folder is
        # that folder's own business.
        class Clusters
          # One directory's markdown, and what to do with it.
          Cluster = Data.define(:dir, :files, :kind, :skip) do
            def size = files.size
          end

          # Directories that hold tests, recordings and dependencies rather
          # than documentation, whatever their density.
          NOISE = %w[spec specs test tests fixtures fixture evals cypress e2e node_modules vendor tmp log
                     coverage dist build target .git .github .plans].freeze
          FROZEN = %w[before archive archived old legacy deprecated].freeze
          MIN_FILES = 2
          MAX_DEPTH = 3

          # @param repo [Site::Repo]
          # @param ignore [Array<String>] directories the wiki itself is written to
          def initialize(repo, ignore: [])
            @repo = repo
            @ignore = ignore
          end

          # @return [Array<Cluster>] densest first, skipped ones last
          def call
            by_dir = markdown.group_by { |f| File.dirname(f) }
            by_dir = roll_up(by_dir)
            clusters = by_dir.map { |dir, files| classify(dir, files.sort, by_dir) }
            clusters.sort_by { |c| [c.skip ? 1 : 0, -c.size, c.dir] }
          end

          private

          # Every markdown file git would track, minus top-level files: those
          # (README, CHANGELOG) are lifted individually, not collected.
          def markdown
            files = tracked || @repo.glob("**/*.md")
            files.select { |f| f.end_with?(".md", ".markdown") && f.include?("/") }
                 .reject { |f| @ignore.any? { |i| f.start_with?("#{i}/") } }
          end

          def tracked
            out, status = Open3.capture2("git", "-C", @repo.root, "ls-files", "--cached", "--others",
                                         "--exclude-standard", err: File::NULL)
            status.success? && !out.empty? ? out.lines.map(&:chomp) : nil
          end

          # A directory with a single file folds into its parent, so
          # docs/a/x.md and docs/b/y.md count toward docs/. A frozen copy
          # never does: docs/before/x.md is not part of docs/.
          def roll_up(by_dir)
            out = Hash.new { |h, k| h[k] = [] }
            by_dir.each do |dir, files|
              fold = files.size < MIN_FILES && dir.include?("/") && !(NOISE + FROZEN).include?(File.basename(dir))
              target = fold ? File.dirname(dir) : dir
              out[target].concat(files)
            end
            out
          end

          def classify(dir, files, all)
            segments = dir.split("/")
            reason = skip_reason(segments, dir, all)
            Cluster.new(dir:, files:, kind: kind(files), skip: reason)
          end

          def skip_reason(segments, dir, all)
            noise = segments.find { |s| NOISE.include?(s) } and return "#{noise}/ holds tests or tooling"
            frozen = segments.find { |s| FROZEN.include?(s) } and return "#{frozen}/ looks like a frozen copy"
            return "#{segments.size} levels deep" if segments.size > MAX_DEPTH
            return "only #{all[dir].size} file" if all[dir].size < MIN_FILES
            return "the same layout repeats under its siblings, like recordings" if repeated?(dir, all)

            nil
          end

          # Siblings with the same file names, three or more of them: one case
          # per folder, each holding the same files.
          def repeated?(dir, all)
            parent = File.dirname(dir)
            names = ->(d) { all[d].map { |f| File.basename(f) }.sort }
            siblings = all.keys.select { |d| File.dirname(d) == parent && d != dir }
            siblings.count { |s| names.call(s) == names.call(dir) } >= 2
          end

          def kind(files)
            docs = files.first(20).map { |f| Site::Document.new(@repo.read(f), f) }
            return "frontmatter_table" if docs.count(&:frontmatter) > docs.size / 2
            return "diagrams" if docs.count { |d| d.text.include?("```mermaid") } > docs.size / 2

            "collection"
          end
        end
      end
    end
  end
end
