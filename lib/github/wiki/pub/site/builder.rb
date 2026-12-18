# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # Builds every page the config declares. It is also the object page
        # types and plugin renderers receive: the public methods below are the
        # whole API they may use.
        class Builder
          # What a build produced.
          Result = Data.define(:pages, :problems)

          attr_reader :repo, :config, :links

          # @param repo [Repo]
          # @param config [Config]
          # @param link_style [String] "repo" or "wiki"
          # @param ref [String, nil] overrides project.ref
          # @param out [String, nil] the wiki's directory (default: project.out).
          #   Neither it nor project.out is ever a source: committing the
          #   generated pages must not change what the next build writes.
          def initialize(repo:, config:, link_style: "repo", ref: nil, out: nil)
            @repo = repo
            @config = config
            @wiki_dirs = [config.out, out].compact.filter_map { |d| inside(d) }.uniq
            @links = Links.new(repo:, base: config.repo_url, ref: ref || config.ref, style: link_style,
                               report: method(:problem))
            @lifter = Lifter.new(self)
            @commands = Commands.new(root: repo.root, allowed: config.allow_commands?)
            @pages = []
            @used = Set.new
            @problems = []
            @later = []
            @documents = {}
          end

          # @return [Result]
          def build
            Plugins.load(@repo, @config.renderers)
            register_file_pages
            @config.pages.each { |cfg| build_page(cfg) }
            Chrome.new(self).add(@pages)
            fill_drift
            Result.new(pages: @pages.dup, problems: @problems.uniq)
          end

          # ── the API page types and renderers use ─────────────────────────────

          # @return [Document] the file at +path+ (empty when it is missing)
          def doc(path) = @documents[path] ||= Document.new(@repo.read(path), path)

          # Record +path+ as a source of the page being built, and as used, so
          # drift does not report it as uncovered.
          #
          # @return [String] +path+
          def cite(path)
            @used << path
            @sources << path if @sources && !@sources.include?(path)
            path
          end

          # @return [String] a link to a repository file
          def source(path, label: nil) = @links.source(path, label:)

          # @return [String] a link to another wiki page
          def page_link(title, label: nil) = @links.page(title, label:)

          # Lift one `from:` entry: a file's section, or a command's.
          #
          # @param entry [Hash]
          # @param level [Integer]
          # @return [String]
          def lift_entry(entry, level: 2)
            return lift(entry, @commands.document(entry["command"]), label: "the output of `#{entry['command']}`", level:) if entry["command"]

            path = cite(entry.fetch("file"))
            unless @repo.file?(path)
              problem("#{path} is named in #{@config.path} and does not exist")
              return "> [!WARNING]\n> `#{path}` does not exist. Fix the entry in `#{@config.path}`.\n"
            end
            lift(entry, doc(path), label: source(path), level:)
          end

          # @see Lifter#lift
          def lift(entry, document, label:, level: 2) = @lifter.lift(entry, document, label:, level:)

          # Record a problem: it is printed after the build and listed on the
          # drift page.
          def problem(message) = @problems << message

          # Queue a block that builds pages once the current page is done. A
          # page type cannot build a page from inside another page's body: the
          # two would share one list of sources.
          def later(&block) = @later << block

          # Build one page and add it.
          #
          # @yieldreturn [String] the page body
          # @return [Page]
          def page(title, parent: nil, purpose: nil, sources: [], sidebar: true)
            @sources = sources.dup
            body = yield
            Page.build(title:, parent:, purpose:, sidebar:, sources: @sources, body:).tap { |p| @pages << p }
          ensure
            @sources = nil
          end

          # @param paths [Array<String>] repo-relative; none means every file
          # @return [String] YYYY-MM-DD of the newest commit to +paths+, the
          #   wiki's own directories left out
          def commit_date(paths = []) = @repo.last_commit_date(paths.sort, exclude: @wiki_dirs)

          # @return [Array<String>] the repo-relative directories the wiki is
          #   written to; their files are never documentation
          def wiki_dirs = @wiki_dirs.dup

          # @return [Set<String>] every path a page has cited so far
          def used = @used.dup

          # @return [Array<Page>] the pages built so far
          def pages = @pages.dup

          # @return [Array<String>] every problem recorded so far
          def problems = @problems.uniq

          private

          # @return [String, nil] +dir+ relative to the root, nil when outside it
          def inside(dir)
            full = File.expand_path(dir, @repo.root)
            full.delete_prefix("#{@repo.root}/") if full.start_with?("#{@repo.root}/")
          end

          # Pages whose whole content is one file are known before any page is
          # built, so a link written on page one can point at page twenty.
          def register_file_pages
            @config.pages.each do |cfg|
              Array(cfg["from"]).each do |entry|
                @links.file_pages[entry["file"]] ||= cfg["title"] if entry["whole"] && entry["file"] && !entry["title"]
              end
              Kinds.for(cfg).each { |kind| kind.new(self).register(cfg) }
            end
          end

          def build_page(cfg)
            page(cfg.fetch("title"), parent: cfg["parent"], purpose: cfg["purpose"],
                                     sidebar: cfg.fetch("sidebar", true)) do
              out = +""
              out << "#{cfg['intro'].strip}\n\n" if cfg["intro"]
              Kinds.for(cfg).each { |kind| out << kind.new(self).call(cfg).to_s << "\n" }
              out
            end
            @later.shift(@later.size).each(&:call)
          end

          # Drift is filled in last, once every other page, and the problems
          # building them found, exist.
          def fill_drift
            @config.pages.select { |cfg| cfg["drift"] }.each do |cfg|
              index = @pages.index { |p| p.title == cfg["title"] }
              body = @pages[index].body + Drift.new(self).render
              @pages[index] = @pages[index].with(body:)
            end
          end
        end
      end
    end
  end
end
