# frozen_string_literal: true

require "json"
require "open3"

module Github
  module Wiki
    module Pub
      module Discovery
        # Who the project says it is, read from top-level manifests only: a
        # nested package.json (web/, a workspace member) names a part, not the
        # whole. Every value remembers which file it came from.
        class Identity
          # One guessed value and where it came from.
          Fact = Data.define(:value, :source)

          attr_reader :name, :title, :tagline, :repo, :repo_url

          # @param repo [Site::Repo]
          def initialize(repo)
            @repo = repo
            @manifest = manifests.first || {}
            @name = pick(@manifest[:name], from_remote && [from_remote.split("/").last, "git remote origin"],
                         [File.basename(repo.root), "the directory name"])
            @title = pick(readme_title, [Site::Markdown.titleize(@name.value), "the name"])
            @tagline = pick(@manifest[:summary], readme_paragraph, ["", "nothing found"])
            @repo_url = pick(github(@manifest[:homepage]), from_remote && ["https://github.com/#{from_remote}", "git remote origin"],
                             ["https://github.com/OWNER/#{@name.value}", "a placeholder: set it"])
          end

          # @return [Array<Hash>] every manifest found, best first
          def manifests
            @manifests ||= [gemspec, cargo, package_json, pyproject, go_mod, mix, rails].compact
          end

          private

          # The first non-empty candidate. A candidate is [value, source] or nil.
          def pick(*candidates)
            value, source = candidates.compact.find { |(v, _s)| !v.to_s.strip.empty? }
            Fact.new(value: value.to_s.strip, source:)
          end

          def gemspec
            path = @repo.glob("*.gemspec").first or return nil
            text = @repo.read(path)
            field = ->(key) { text[/\.#{key}\s*=\s*(["'])(.+?)\1/, 2] }
            { name: [field.call("name"), path], summary: [field.call("summary"), path], homepage: [field.call("homepage"), path] }
          end

          def cargo
            text = @repo.read("Cargo.toml") or return nil
            package = text[/^\[package\]\s*\n(.*?)(?=^\[|\z)/m, 1].to_s
            field = ->(key) { package[/^#{key}\s*=\s*"(.*?)"/, 1] }
            { name: [field.call("name"), "Cargo.toml"], summary: [field.call("description"), "Cargo.toml"],
              homepage: [field.call("repository") || field.call("homepage"), "Cargo.toml"] }
          end

          def package_json
            data = JSON.parse(@repo.read("package.json") || (return nil))
            repo = data["repository"].is_a?(Hash) ? data.dig("repository", "url") : data["repository"]
            { name: [data["name"], "package.json"], summary: [data["description"], "package.json"],
              homepage: [repo || data["homepage"], "package.json"] }
          rescue JSON::ParserError
            nil
          end

          def pyproject
            text = @repo.read("pyproject.toml") or return nil
            field = ->(key) { text[/^#{key}\s*=\s*"(.*?)"/, 1] }
            { name: [field.call("name"), "pyproject.toml"], summary: [field.call("description"), "pyproject.toml"],
              homepage: [text[/^(?:Repository|Homepage|repository|homepage)\s*=\s*"(.*?)"/, 1], "pyproject.toml"] }
          end

          def go_mod
            mod = @repo.read("go.mod").to_s[/^module\s+(\S+)/, 1] or return nil
            { name: [mod.split("/").last, "go.mod"], homepage: ["https://#{mod}", "go.mod"] }
          end

          def mix
            text = @repo.read("mix.exs") or return nil
            { name: [text[/app:\s*:(\w+)/, 1], "mix.exs"], summary: [text[/description:\s*"(.*?)"/, 1], "mix.exs"] }
          end

          def rails
            mod = @repo.read("config/application.rb").to_s[/^module\s+(\w+)/, 1] or return nil
            { name: [Site::Markdown.snake(mod), "config/application.rb"] }
          end

          def readme = @readme ||= Site::Document.new(@repo.read(@repo.glob("README*").first.to_s), "README.md")

          def readme_title
            title = readme.title&.gsub(/!\[.*?\]\(.*?\)|<[^>]+>/, "")&.strip
            title.to_s.empty? ? nil : [title, "the README's first heading"]
          end

          def readme_paragraph
            para = readme.preamble.split(/\n\s*\n/).find { |p| p.match?(/\A[[:alpha:]*_`]/) && !p.lstrip.start_with?("[!") }
            para && [Site::Markdown.summary(para, limit: 200).gsub("\\|", "|"), "the README's first paragraph"]
          end

          def github(candidate)
            url, source = candidate
            slug = url.to_s[%r{github\.com[/:]([^/\s]+/[^/\s#?]+)}, 1] or return nil
            ["https://github.com/#{slug.delete_suffix('.git')}", source]
          end

          # @return [String, nil] "owner/name" from origin
          def from_remote
            return @from_remote if defined?(@from_remote)

            out, status = Open3.capture2("git", "-C", @repo.root, "remote", "get-url", "origin", err: File::NULL)
            @from_remote = status.success? ? out[%r{github\.com[/:]([^/]+/[^/\s]+?)(?:\.git)?\s*\z}, 1] : nil
          end
        end
      end
    end
  end
end
