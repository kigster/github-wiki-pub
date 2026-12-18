# frozen_string_literal: true

require "yaml"

module Github
  module Wiki
    module Pub
      module Site
        # docs/wiki.yml, loaded and checked. Every structural mistake is
        # reported together, before a page is built, so a typo in a parent's
        # title fails loudly instead of orphaning a page.
        class Config
          DEFAULT_PATH = "docs/wiki.yml"

          DEFAULT_FOOTER = "Generated from [{title}]({repo}) by `gwp wiki generate` at the commit of " \
                           "{date}. Do not edit wiki pages by hand."

          attr_reader :path, :data

          # @param path [String] repo-relative path of the config
          # @param repo [Repo]
          # @return [Config]
          # @raise [Error] when the file is missing or invalid
          def self.load(path, repo)
            text = repo.read(path) or raise Error, "no wiki config at #{path}: run `gwp wiki init` first"
            data = YAML.safe_load(text, aliases: true)
            raise Error, "#{path} must be a YAML mapping" unless data.is_a?(Hash)

            new(data, path).tap(&:validate!)
          rescue Psych::Exception => e
            raise Error, "#{path} is not valid YAML: #{e.message}"
          end

          # @param data [Hash]
          # @param path [String]
          def initialize(data, path)
            @data = data
            @path = path
          end

          def project = @data.fetch("project", {})
          def name = project.fetch("name")
          def title = project["title"] || Markdown.titleize(name)
          def tagline = project["tagline"].to_s.strip
          def repo_url = project.fetch("repo").delete_suffix("/").delete_suffix(".git")
          def ref = project.fetch("ref", "main")
          def out = project.fetch("out", "wiki")
          def allow_commands? = project["allow_commands"] == true
          def home = @data.fetch("home", {})
          def sidebar_depth = Integer(@data.dig("sidebar", "depth") || 3)
          def footer = @data.fetch("footer", DEFAULT_FOOTER)
          def renderers = @data["renderers"]
          def drift = @data.fetch("drift", {})

          # @return [Array<Hash>]
          def pages = @data.fetch("pages", [])

          # @raise [Error] listing every problem found
          def validate!
            problems = Validator.new(@data).problems
            return if problems.empty?

            raise Error, "#{path} is invalid:\n#{problems.map { |p| "  - #{p}" }.join("\n")}"
          end
        end
      end
    end
  end
end
