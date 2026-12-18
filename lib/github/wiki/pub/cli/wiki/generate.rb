# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module CLI
        module Wiki
          # Builds the wiki pages docs/wiki.yml declares.
          class Generate < SiteCommand
            desc "Build the wiki pages docs/wiki.yml declares"

            option :out, aliases: ["-o"], desc: "Write the pages here (default: project.out, usually wiki/)"
            option :link_style, default: "repo", values: %w[repo wiki],
                                desc: "repo: links end in .md, for browsing in the repository; wiki: for the GitHub wiki"
            option :format, type: :boolean, default: true, desc: "Run mdformat when its GFM plugin is installed"

            example ["", "--out /tmp/wiki --link-style wiki", "--root ../other-project --no-format"]

            def call(out: nil, link_style: "repo", format: true, **)
              outcome = Site.generate(**site_args(**), out:, link_style:, format:)
              report(outcome.problems)
              report_format(outcome.formatted)
              self.out.puts "#{outcome.files.size} pages written to #{File.dirname(outcome.files.first)}"
            end
          end
        end
      end
    end
  end
end
