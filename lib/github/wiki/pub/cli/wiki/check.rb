# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module CLI
        module Wiki
          # Fails when the committed wiki pages are not what generate would
          # write: the CI step that keeps the wiki honest.
          class Check < SiteCommand
            desc "Exit 1 when the wiki pages are stale"

            option :out, aliases: ["-o"], desc: "The pages to check (default: project.out)"
            option :link_style, default: "repo", values: %w[repo wiki], desc: "The link style the pages were built with"
            option :format, type: :boolean, default: true, desc: "Run mdformat, as generate does"

            example ["", "--out wiki"]

            def call(out: nil, link_style: "repo", format: true, **)
              outcome = Site.check(**site_args(**), out:, link_style:, format:)
              report(outcome.problems)
              report_format(outcome.formatted)
              if outcome.stale.empty?
                self.out.puts "wiki is current: #{outcome.files.size} pages"
                return
              end

              err.puts "wiki is stale, run `gwp wiki generate`:"
              outcome.stale.each { |name| err.puts "  - #{name}" }
              exit 1
            end
          end
        end
      end
    end
  end
end
