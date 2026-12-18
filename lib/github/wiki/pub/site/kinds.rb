# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # The page types: one class per content key a page in the config may
        # carry. A page may combine several; they render in this order.
        module Kinds
          # Every page type answers to these two.
          class Base
            # @param site [Builder]
            def initialize(site) = @site = site

            # Called before any page is built, to claim whole-file pages.
            def register(_cfg) = nil

            # @return [String] markdown for the page body
            def call(_cfg) = raise NotImplementedError

            private

            # A glob that matches nothing is almost always a typo in a path;
            # it would otherwise leave the page silently empty.
            #
            # @return [Array<String>] the glob's matches
            def glob(pattern, cfg, kind)
              found = @site.repo.glob(pattern)
              @site.problem("page #{cfg['title'].inspect}: #{kind} `#{pattern}` matches no file") if found.empty?
              found
            end
          end

          # @param cfg [Hash] one page from the config
          # @return [Array<Class>] the page types it uses
          def self.for(cfg) = registry.filter_map { |key, kind| kind if cfg.key?(key) }

          # Config key => page type, in render order.
          def self.registry
            { "from" => From, "collection" => Collection, "frontmatter_table" => FrontmatterTable,
              "diagrams" => Diagrams, "justfile" => Justfile, "ci" => Ci, "renderer" => Renderer }
          end
        end
      end
    end
  end
end
