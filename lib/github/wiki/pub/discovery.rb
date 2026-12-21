# frozen_string_literal: true

require "open3"

module Github
  module Wiki
    module Pub
      # Drafts a first wiki config from what a repository already holds.
      module Discovery
        module_function

        # @param root [String] the repository root
        # @param out [String] where the wiki will be written; its pages are not documentation
        # @return [String] the draft YAML
        def draft(root:, out: "wiki")
          repo = Site::Repo.new(root)
          Draft.new(repo:, identity: Identity.new(repo), clusters: Clusters.new(repo, ignore: [out]).call,
                    ref: default_branch(root), out:).call
        end

        # origin's default branch, else the current one, else main.
        #
        # @return [String]
        def default_branch(root)
          head, = Open3.capture2("git", "-C", root, "symbolic-ref", "--short", "refs/remotes/origin/HEAD", err: File::NULL)
          return head.strip.delete_prefix("origin/") unless head.strip.empty?

          current, = Open3.capture2("git", "-C", root, "branch", "--show-current", err: File::NULL)
          current.strip.empty? ? "main" : current.strip
        end
      end
    end
  end
end
