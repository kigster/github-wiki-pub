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
        Outcome = Data.define(:remote, :files, :commit, :pushed, :problems)

        # The wiki repository does not exist until its first page is saved in
        # the web UI; GitHub offers no API to create it.
        MISSING = <<~TEXT
          The wiki repository %<remote>s does not exist yet. GitHub creates it only
          after the first page is saved in the web UI:

            1. Open %<url>s/wiki and click "Create the first page".
            2. Save it with any content (it will be replaced).
            3. Run `gwp wiki publish` again.
        TEXT

        # @param root [String] the repository root
        # @param config [String]
        # @param remote [String, nil] overrides the clone URL
        # @param dry_run [Boolean] commit in a throwaway clone, push nothing
        # @param shell [#call] runs argv with chdir:, returns [output, success]
        def initialize(root:, config: Site::Config::DEFAULT_PATH, remote: nil, dry_run: false, ref: nil, shell: nil)
          @root = root
          @config = config
          @remote = remote
          @dry_run = dry_run
          @ref = ref
          @shell = shell || method(:run)
        end

        # @return [Outcome]
        # @raise [Error] when the wiki repository cannot be cloned or pushed
        def call
          cfg = Site::Config.load(@config, Site::Repo.new(@root))
          Dir.mktmpdir("gwp-publish") do |tmp|
            stage = File.join(tmp, "stage")
            clone = File.join(tmp, "clone")
            built = Site.generate(root: @root, config: @config, out: stage, link_style: "wiki", ref: @ref)
            remote = clone!(cfg, clone)
            sync(stage, clone)
            commit = commit!(clone, cfg)
            push!(clone, remote) if commit && !@dry_run
            Outcome.new(remote:, files: built.files.map { |f| File.basename(f) }, commit:,
                        pushed: !commit.nil? && !@dry_run, problems: built.problems)
          end
        end

        # @return [Array<String>] where to clone from, in order
        def remotes(cfg)
          return [@remote] if @remote

          slug = cfg.repo_url[%r{github\.com[/:](.+?)/?\z}, 1] or raise Error, "project.repo is not a GitHub URL: #{cfg.repo_url}"
          ["git@github.com:#{slug}.wiki.git", "https://github.com/#{slug}.wiki.git"]
        end

        private

        def clone!(cfg, dir)
          remotes(cfg).each do |remote|
            FileUtils.rm_rf(dir)
            _out, ok = git(Dir.tmpdir, *credential(remote), "clone", "--quiet", "--depth", "1", remote, dir)
            return remote if ok
          end
          raise Error, format(MISSING, remote: remotes(cfg).first, url: cfg.repo_url)
        end

        # Over HTTPS, borrow gh's login: the SSH key may not be loaded.
        def credential(remote)
          remote.start_with?("https://github.com/") ? ["-c", "credential.helper=!gh auth git-credential"] : []
        end

        # Remove the pages this gem wrote, keep hand-written ones, copy ours in.
        def sync(stage, clone)
          Dir.glob(File.join(clone, "*.md")).each { |f| File.delete(f) if Site::Writer.generated?(f) }
          Dir.glob(File.join(stage, "*.md")).each { |f| FileUtils.cp(f, clone) }
        end

        def commit!(clone, cfg)
          git(clone, "add", "--all")
          _out, clean = git(clone, "diff", "--cached", "--quiet")
          return nil if clean

          message = "Regenerate the #{cfg.title} wiki from #{cfg.ref}"
          _out, ok = git(clone, "-c", "user.name=gwp", "-c", "user.email=gwp@users.noreply.github.com",
                         "commit", "--quiet", "-m", message)
          raise Error, "git commit failed in #{clone}" unless ok

          git(clone, "rev-parse", "--short", "HEAD").first.strip
        end

        def push!(clone, remote)
          out, ok = git(clone, *credential(remote), "push", "--quiet", "origin", "HEAD")
          raise Error, "git push to #{remote} failed: #{out.strip}" unless ok
        end

        def git(dir, *args) = @shell.call(["git", *args], chdir: dir)

        def run(argv, chdir:)
          out, status = Open3.capture2e(*argv, chdir:)
          [out, status.success?]
        end
      end
    end
  end
end
