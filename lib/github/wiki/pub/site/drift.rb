# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # The drift page: what in the repository the wiki does not say, and
        # what the wiki says that the repository no longer backs.
        #
        #   drift:
        #     uncovered: docs/**/*.md          # every one of these should be on a page
        #     exempt: [docs/badges/**]         # ...except these
        #
        # The config itself and the wiki's own pages (Repo#ignored) are never
        # uncovered, so a wiki generated under docs/ does not report itself.
        class Drift
          # @param site [Builder]
          def initialize(site) = @site = site

          # @return [String]
          def render
            rows = Kinds::Diagrams.drift(@site) + uncovered + problems
            rows = [["Everything is covered", "✅ Nothing to report."]] if rows.empty?
            "## Findings\n\n#{Markdown.table(%w[Check Finding], rows)}"
          end

          private

          def uncovered
            spec = @site.config.drift
            pattern = spec["uncovered"] or return []
            exempt = Array(spec["exempt"]).flat_map { |g| @site.repo.glob(g) } + [@site.config.path]
            (@site.repo.glob(pattern) - exempt - @site.used.to_a).map do |path|
              ["Every document is on a page", "⚠️ #{@site.source(path)} is on no wiki page."]
            end
          end

          def problems
            @site.problems.map { |p| ["Sources resolve", "❌ #{Markdown.cell(p)}"] }
          end
        end
      end
    end
  end
end
