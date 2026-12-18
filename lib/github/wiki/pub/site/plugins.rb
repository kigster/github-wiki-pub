# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # The project's own renderers. The config's `renderers:` names a Ruby
        # file in the repository; it calls Github::Wiki::Pub.renderer(:name)
        # once per page body it can draw. That file runs as trusted project
        # code, the same as a Rakefile.
        module Plugins
          module_function

          # @return [Hash{String => Proc}]
          def registry = @registry ||= {}

          # @param name [#to_s]
          # @yieldparam cfg [Hash] the page's config
          # @yieldparam site [Builder]
          # @yieldreturn [String] the page body
          def register(name, &block) = registry[name.to_s] = block

          def fetch(name) = registry[name.to_s]

          def reset!
            registry.clear
            @loaded = {}
          end

          # Load the renderers file, once per path.
          #
          # @param repo [Repo]
          # @param path [String, nil]
          def load(repo, path)
            return unless path

            full = repo.abs(path)
            raise Error, "renderers file #{path} does not exist" unless File.file?(full)

            @loaded ||= {}
            @loaded[full] ||= Kernel.load(full) || true
          end
        end
      end
    end
  end
end
