# frozen_string_literal: true

require "fileutils"

module Github
  module Wiki
    module Pub
      module CLI
        module Wiki
          # Drafts docs/wiki.yml from what the repository already holds.
          class Init < Command
            desc "Draft docs/wiki.yml from the repository's markdown and manifests"

            option :root, default: ".", desc: "The repository root"
            option :config, default: Site::Config::DEFAULT_PATH, desc: "Where to write the draft, relative to --root"
            option :out, default: "wiki", desc: "The directory the wiki will be generated into"
            option :overwrite, type: :boolean, default: false, desc: "Replace an existing config"
            option :dry_run, type: :boolean, default: false, aliases: ["-n"], desc: "Print the draft, write nothing"

            example ["", "--dry-run", "--root ../other-project --out docs/wiki"]

            def call(root: ".", config: Site::Config::DEFAULT_PATH, out: "wiki", overwrite: false, dry_run: false, **)
              root = File.expand_path(root)
              draft = Discovery.draft(root:, out:)
              return self.out.print(draft) if dry_run

              path = File.expand_path(config, root)
              raise Error, "#{config} already exists; pass --overwrite to replace it" if File.exist?(path) && !overwrite

              FileUtils.mkdir_p(File.dirname(path))
              File.write(path, draft)
              self.out.puts "#{config} drafted: edit it, then run `gwp wiki generate`"
            end
          end
        end
      end
    end
  end
end
