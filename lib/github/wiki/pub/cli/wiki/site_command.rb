# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module CLI
        module Wiki
          # Shared by the commands that read docs/wiki.yml.
          class SiteCommand < Command
            def self.inherited(subclass)
              super
              subclass.option :root, default: ".", desc: "The repository root"
              subclass.option :config, default: Site::Config::DEFAULT_PATH, desc: "The wiki config, relative to --root"
              subclass.option :ref, desc: "Git ref source links point at (default: project.ref)"
            end

            private

            # Problems are the repository's, not the command's: print them and
            # carry on, so one stale link does not hide every other page.
            def report(problems)
              return if problems.empty?

              err.puts "#{problems.size} problem#{'s' unless problems.size == 1} in the sources:"
              problems.each { |p| err.puts "  - #{p}" }
            end

            # Say so when mdformat was asked for and could not run: pages
            # built here and on a machine that has it differ byte for byte.
            def report_format(formatted)
              return unless formatted == false

              err.puts "mdformat with its GFM plugin (mdformat-gfm) is not installed: pages were written unformatted"
            end

            def site_args(root:, config:, ref: nil, **) = { root: File.expand_path(root), config:, ref: }
          end
        end
      end
    end
  end
end
