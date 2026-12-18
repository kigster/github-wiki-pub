# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        module Kinds
          # `from:` — sections lifted verbatim, in the order listed.
          class From < Base
            def call(cfg) = Array(cfg["from"]).map { |entry| @site.lift_entry(entry) }.join("\n")
          end
        end
      end
    end
  end
end
