# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        module Kinds
          # `renderer: name` — a project's own page body, registered by the
          # file `renderers:` names with Github::Wiki::Pub.renderer.
          class Renderer < Base
            def call(cfg)
              name = cfg.fetch("renderer").to_s
              block = Plugins.fetch(name) or raise Error, "page #{cfg['title'].inspect} names renderer " \
                                                          "#{name.inspect}, and no renderer has that name"
              block.call(cfg, @site).to_s
            end
          end
        end
      end
    end
  end
end
