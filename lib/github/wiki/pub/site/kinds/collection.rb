# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        module Kinds
          # `collection: {glob:, files:, exclude:}` — one child page per file,
          # titled by its H1, and an index table on this page.
          #
          # A file claimed by an explicit `files:` list elsewhere in the config
          # is left out of every `glob:`, so it appears once.
          class Collection < Base
            def register(cfg)
              files(cfg).each { |f| @site.links.file_pages[f] ||= title(f) }
            end

            def call(cfg)
              list = files(cfg, report: true)
              list.each do |path|
                @site.later do
                  @site.page(title(path), parent: cfg["title"], sources: [@site.cite(path)]) do
                    @site.lift({ "whole" => true }, @site.doc(path), label: @site.source(path))
                  end
                end
              end
              Markdown.table(%w[Page Summary], list.map { |f| [@site.page_link(title(f)), summary(f)] })
            end

            private

            def files(cfg, report: false)
              spec = cfg.fetch("collection")
              return Array(spec["files"]) if spec["files"]

              excluded = Array(spec["exclude"]).flat_map { |g| @site.repo.glob(g) } + claimed
              found = report ? glob(spec.fetch("glob"), cfg, "collection") : @site.repo.glob(spec.fetch("glob"))
              found - excluded
            end

            def claimed = @site.config.pages.flat_map { |p| Array(p.dig("collection", "files")) }

            def title(path) = @site.doc(path).title || Markdown.titleize(File.basename(path, ".*"))

            # The preamble's prose: callouts, tables and headings say little in
            # one cell.
            def summary(path)
              prose = Markdown.strip_comments(@site.doc(path).preamble).lines
                              .reject { |l| l.lstrip.start_with?(">", "|", "#", "!", "[!") }.join
              Markdown.summary(prose, limit: 200)
            end
          end
        end
      end
    end
  end
end
