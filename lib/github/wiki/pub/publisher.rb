# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

module Github
  module Wiki
    module Pub
      # Publishes a generated wiki to the repository's `.wiki.git`: clone,
      # replace only the pages this gem wrote, commit, push.
      class Publisher
        # What a publish did. +commit+ is nil when nothing changed.
        # +formatted+ as in Site::Outcome.
        Outcome = Data.define(:remote, :files, :commit, :pushed, :problems, :formatted)

        # The wiki repository does not exist until its first page is saved in
        # the web UI; GitHub offers no API to create it.
        MISSING = <<~TEXT
          The wiki repository %<remote>s does not exist yet. GitHub creates it only
          after the first page is saved in the web UI:

            1. Open %<url>s/wiki and click "Create the first page".
            2. Save it with any content (it will be replaced).
            3. Run `gwp wiki publish` again.
        TEXT
        # What git prints for a repository that is not there: GitHub over SSH
        # and HTTPS, and a local path.
        NOT_FOUND = /repository not found|repository '[^']*' (?:not found|does not exist)/i

        # @param root [String] the repository root
        # @param config [String]
        # @param remote [String, nil] overrides the clone URL
        # @param dry_run [Boolean] commit in a throwaway clone, push nothing
        # @param ref [String, nil] overrides project.ref
        # @param format [Boolean] run mdformat, as generate does
        # @param shell [#call] runs argv with chdir:, returns [output, success]
        def initialize(root:, config: Site::Config::DEFAULT_PATH, remote: nil, dry_run: false, ref: nil, format: true,
                       shell: nil)
          @root = root
          @config = config
          @remote = remote
          @dry_run = dry_run
          @ref = ref
          @format = format
          @shell = shell || method(:run)
        end

        # @return [Outcome]
        # @raise [Error] when the wiki repository cannot be cloned or pushed
        def call
          cfg = Site::Config.load(@config, Site::Repo.new(@root))
          Dir.mktmpdir("gwp-publish") do |tmp|
            stage = File.join(tmp, "stage")
            clone = File.join(tmp, "clone")
            built = Site.generate(root: @root, config: @config, out: stage, link_style: "wiki", ref: @ref, format: @format)
            remote = clone!(cfg, clone)
            replaced = sync(stage, clone)
            commit = commit!(clone, cfg)
            push!(clone, remote) if commit && !@dry_run
            Outcome.new(remote:, files: built.files.map { |f| File.basename(f) }, commit:,
                        pushed: !commit.nil? && !@dry_run, problems: built.problems + replaced,
                        formatted: built.formatted)
          end
        end

        # @return [Array<String>] where to clone from, in order
        def remotes(cfg)
          return [@remote] if @remote

          slug = cfg.repo_url[%r{github\.com[/:](.+?)/?\z}, 1] or raise Error, "project.repo is not a GitHub URL: #{cfg.repo_url}"
          ["git@github.com:#{slug}.wiki.git", "https://github.com/#{slug}.wiki.git"]
        end

        private

        # Try each remote in turn. Only git's own "not found" earns the
        # create-the-first-page advice; any other failure (no credentials,
        # no network, a typo in --remote) is shown as git reported it.
        def clone!(cfg, dir)
          failures = remotes(cfg).map do |remote|
            FileUtils.rm_rf(dir)
            out, ok = git(Dir.tmpdir, *credential(remote), "clone", "--quiet", "--depth", "1", remote, dir)
            return remote if ok

            "#{remote}: #{out.strip}"
          end
          said = "git said:\n#{failures.map { |f| "  #{f.gsub("\n", "\n    ")}" }.join("\n")}"
          raise Error, "#{missing_message(cfg)}\n#{said}" if missing?(failures)

          raise Error, "could not clone the wiki repository; #{said}"
        end

        # The create-the-first-page steps are about a GitHub wiki: project.repo's,
        # or the one an explicit --remote names. Any other --remote gets its own advice.
        def missing_message(cfg)
          return format(MISSING, remote: remotes(cfg).first, url: cfg.repo_url) unless @remote

          slug = @remote[%r{github\.com[/:](.+?)\.wiki\.git\z}, 1]
          return format(MISSING, remote: @remote, url: "https://github.com/#{slug}") if slug

          "There is no repository at #{@remote}; check --remote, or create it."
        end

        def missing?(failures) = failures.any? { |f| f.match?(NOT_FOUND) }

        # Over HTTPS, borrow gh's login: the SSH key may not be loaded.
        def credential(remote)
          remote.start_with?("https://github.com/") ? ["-c", "credential.helper=!gh auth git-credential"] : []
        end

        # Remove the pages this gem wrote, keep hand-written ones, copy ours in.
        #
        # The clone is someone else's repository: a page in it may be a
        # symlink to any file on this machine. A symlink is never followed,
        # neither to read its marker nor to write through it; one in the way
        # of a generated page is removed and the page written in its place.
        #
        # @return [Array<String>] a note for each page that was not ours and
        #   was replaced
        def sync(stage, clone)
          Dir.glob(File.join(clone, "*.md")).each do |f|
            File.delete(f) if !File.symlink?(f) && Site::Writer.generated?(f)
          end
          Dir.glob(File.join(stage, "*.md")).filter_map do |f|
            dest = inside!(clone, File.basename(f))
            note = replaced(dest)
            FileUtils.rm_f(dest)
            FileUtils.cp(f, dest)
            note
          end
        end

        # @return [String] +name+'s path in +clone+
        # @raise [Error] when that path would resolve outside the clone
        def inside!(clone, name)
          dest = File.join(clone, name)
          return dest if File.realpath(File.dirname(dest)) == File.realpath(clone)

          raise Error, "refusing to write #{name}: it resolves outside the wiki clone"
        end

        # The placeholder Home.md GitHub asks for is expected to go; any other
        # page in the way was written by hand, or is a link out of the clone.
        def replaced(dest)
          name = File.basename(dest)
          return "the wiki's #{name} is a symlink; replaced it with the generated page" if File.symlink?(dest)
          return nil if !File.exist?(dest) || name == "Home.md"

          "the wiki's #{name} was written by hand; replaced it with the generated page"
        end

        # @return [String, nil] the new commit, or nil when nothing changed
        # @raise [Error] when any git step fails
        def commit!(clone, cfg)
          git!(clone, "add", "--all")
          return nil if git!(clone, "status", "--porcelain").strip.empty?

          message = "Regenerate the #{cfg.title} wiki from #{@ref || cfg.ref}"
          git!(clone, "-c", "user.name=gwp", "-c", "user.email=gwp@users.noreply.github.com",
               "commit", "--quiet", "-m", message)
          git!(clone, "rev-parse", "--short", "HEAD").strip
        end

        def push!(clone, remote)
          out, ok = git(clone, *credential(remote), "push", "--quiet", "origin", "HEAD")
          raise Error, "git push to #{remote} failed: #{out.strip}" unless ok
        end

        def git(dir, *args) = @shell.call(["git", *args], chdir: dir)

        # @return [String] git's output
        # @raise [Error] naming the step and quoting git when it fails
        def git!(dir, *args)
          out, ok = git(dir, *args)
          step = args.find { |a| !a.start_with?("-") && !a.include?("=") }
          raise Error, "git #{step} failed in the wiki clone: #{out.strip}" unless ok

          out
        end

        def run(argv, chdir:)
          out, status = Open3.capture2e(*argv, chdir:)
          [out, status.success?]
        end
      end
    end
  end
end
