# frozen_string_literal: true

require "dry/cli"
require "dry/cli/help"
require "dry/cli/ui"
require "dry/cli/autocomplete/command"
require "shellwords"
require "yaml"
require "zeitwerk"

module Github
  module Wiki
    module Pub
      PROGRAM = "gwp"

      class Error < StandardError; end

      # Register a page renderer from a project's renderers file (the file a
      # wiki config names under `renderers:`).
      #
      # @example
      #   Github::Wiki::Pub.renderer(:states) { |cfg, site| "| ... |" }
      # @param name [#to_s]
      def self.renderer(name, &) = Site::Plugins.register(name, &)
    end
  end
end

loader = Zeitwerk::Loader.for_gem_extension(Github::Wiki)
loader.inflector.inflect("pub" => "Pub", "cli" => "CLI", "ui" => "UI")
loader.setup
