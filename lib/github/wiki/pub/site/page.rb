# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # One wiki page. +sidebar+ false keeps its children out of _Sidebar;
        # +chrome+ marks _Sidebar and _Footer, which are written unframed.
        Page = Data.define(:title, :slug, :parent, :purpose, :sources, :body, :sidebar, :chrome) do
          def self.slug(title)
            title.to_s
                 .gsub("&", " and ")
                 .gsub(/[–—]/, "-")
                 .delete(".'`\"")
                 .gsub(/[^\p{Alnum}-]+/, "-")
                 .squeeze("-")
                 .delete_prefix("-").delete_suffix("-")
          end

          # @return [Page]
          def self.build(title:, body:, parent: nil, purpose: nil, sources: [], sidebar: true, chrome: false)
            slug = chrome ? title : slug(title)
            new(title:, slug:, parent:, purpose:, sources:, body:, sidebar:, chrome:)
          end
        end
      end
    end
  end
end
