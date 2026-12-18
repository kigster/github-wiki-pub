# frozen_string_literal: true

require "tmpdir"

module Github
  module Wiki
    module Pub
      # Builds a GitHub wiki from a repository and its docs/wiki.yml. The
      # facade the CLI calls; everything else in the namespace is behind it.
      module Site
        # What one generate or check produced.
        Outcome = Data.define(:files, :problems, :stale)

        module_function

        # Build every page and write it into +out+ (default: project.out).
        #
        # @param root [String] the repository root
        # @param config [String] the config's path, relative to +root+
        # @param out [String, nil] the output directory, relative to +root+
        # @param link_style [String] "repo" or "wiki"
        # @param ref [String, nil] overrides project.ref
        # @param format [Boolean]
        # @return [Outcome]
        def generate(root:, config: Config::DEFAULT_PATH, out: nil, link_style: "repo", ref: nil, format: true)
          repo = Repo.new(root)
          cfg = Config.load(config, repo)
          builder = Builder.new(repo:, config: cfg, link_style:, ref:)
          result = builder.build
          dir = File.expand_path(out || cfg.out, repo.root)
          files = Writer.new(builder, format:).write(result.pages, dir)
          Outcome.new(files:, problems: result.problems, stale: [])
        end

        # Build into a temporary directory and compare it with +out+.
        #
        # @return [Outcome] +stale+ names every page that differs, is new, or is gone
        def check(root:, config: Config::DEFAULT_PATH, out: nil, link_style: "repo", ref: nil, format: true)
          repo = Repo.new(root)
          dir = File.expand_path(out || Config.load(config, repo).out, repo.root)
          Dir.mktmpdir("gwp-check") do |tmp|
            fresh = generate(root:, config:, out: tmp, link_style:, ref:, format:)
            Outcome.new(files: fresh.files, problems: fresh.problems, stale: diff(tmp, dir))
          end
        end

        # @return [Array<String>] page file names that differ between the two
        def diff(fresh, current)
          ours = ->(d) { Dir.glob(File.join(d, "*.md")).select { |f| Writer.generated?(f) }.map { |f| File.basename(f) } }
          names = (ours.call(fresh) | ours.call(current)).sort
          names.reject do |name|
            a = File.join(fresh, name)
            b = File.join(current, name)
            File.file?(a) && File.file?(b) && File.read(a) == File.read(b)
          end
        end
      end
    end
  end
end
