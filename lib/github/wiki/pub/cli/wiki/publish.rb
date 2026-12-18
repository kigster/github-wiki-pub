# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module CLI
        module Wiki
          # Builds the wiki with wiki-style links and pushes it to the
          # repository's .wiki.git.
          class Publish < SiteCommand
            desc "Build the wiki and push it to the repository's GitHub wiki"

            option :remote, desc: "Clone and push this URL instead of <project.repo>.wiki.git"
            option :dry_run, type: :boolean, default: false, aliases: ["-n"],
                             desc: "Build and commit in a throwaway clone, push nothing"
            option :format, type: :boolean, default: true, desc: "Run mdformat when its GFM plugin is installed"

            example ["", "--dry-run", "--remote git@github.com:acme/widget.wiki.git"]

            def call(remote: nil, dry_run: false, format: true, **)
              outcome = Publisher.new(**site_args(**), remote:, dry_run:, format:).call
              report(outcome.problems)
              report_format(outcome.formatted)
              out.puts summary(outcome, dry_run)
            end

            private

            def summary(outcome, dry_run)
              return "#{outcome.remote}: already current, #{outcome.files.size} pages" unless outcome.commit
              return "#{outcome.remote}: would push #{outcome.commit} (#{outcome.files.size} pages, dry run)" if dry_run

              "#{outcome.remote}: pushed #{outcome.commit} (#{outcome.files.size} pages)"
            end
          end
        end
      end
    end
  end
end
