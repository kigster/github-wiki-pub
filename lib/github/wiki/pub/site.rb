# frozen_string_literal: true

require "tmpdir"

module Github
  module Wiki
    module Pub
      # Builds a GitHub wiki from a repository and its docs/wiki.yml. The
      # facade the CLI calls; everything else in the namespace is behind it.
      module Site
        # What one generate or check produced. +formatted+ is whether
        # mdformat ran: false when it was asked for and is not installed with
        # its GFM plugin, nil when it was not asked for.
        Outcome = Data.define(:files, :problems, :stale, :formatted)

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
          cfg = Config.load(config, Repo.new(root))
          dir = File.expand_path(out || cfg.out, root)
          build(root, cfg, wiki: dir, into: dir, link_style:, ref:, format:)
        end

        # Build into a temporary directory and compare it with +out+.
        #
        # @return [Outcome] +stale+ names every page that differs, is new, or is gone
        def check(root:, config: Config::DEFAULT_PATH, out: nil, link_style: "repo", ref: nil, format: true)
          cfg = Config.load(config, Repo.new(root))
          dir = File.expand_path(out || cfg.out, root)
          Dir.mktmpdir("gwp-check") do |tmp|
            build(root, cfg, wiki: dir, into: tmp, link_style:, ref:, format:)
              .with(stale: diff(tmp, dir, footer: Chrome.footer_template(cfg)))
          end
        end

        # @param wiki [String] the wiki's directory: neither it nor project.out
        #   is ever a source (see Repo#ignored)
        # @param into [String] where to write the pages
        # @return [Outcome]
        def build(root, cfg, wiki:, into:, link_style:, ref:, format:)
          repo = Repo.new(root, ignore: [cfg.out, wiki])
          builder = Builder.new(repo:, config: cfg, link_style:, ref:)
          result = builder.build
          writer = Writer.new(builder, format:)
          files = writer.write(result.pages, into)
          Outcome.new(files:, problems: result.problems, stale: [], formatted: writer.formatted)
        end
        private_class_method :build

        # @return [Array<String>] page file names that differ between the
        #   two, the generation stamps aside (see Writer.comparable)
        def diff(fresh, current, footer:)
          ours = ->(d) { Dir.glob(File.join(d, "*.md")).select { |f| Writer.generated?(f) }.map { |f| File.basename(f) } }
          names = (ours.call(fresh) | ours.call(current)).sort
          names.reject do |name|
            a = File.join(fresh, name)
            b = File.join(current, name)
            File.file?(a) && File.file?(b) &&
              Writer.comparable(name, File.read(a), footer:) == Writer.comparable(name, File.read(b), footer:)
          end
        end
      end
    end
  end
end
