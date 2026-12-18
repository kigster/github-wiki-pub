# frozen_string_literal: true

require "date"
require "open3"

module Github
  module Wiki
    module Pub
      module Site
        # Read-only view of the repository a wiki is built from. Every path is
        # repo-relative, so source links and file reads cannot disagree about
        # what was read.
        class Repo
          attr_reader :root

          # @param root [String] the repository root
          def initialize(root) = @root = File.expand_path(root)

          # @param rel [String]
          # @return [String]
          def abs(rel) = rel.start_with?("/") ? rel : File.join(@root, rel)

          def exist?(rel) = File.exist?(abs(rel))
          def file?(rel) = File.file?(abs(rel))

          # @return [String, nil] the file's text, or nil when it is missing
          def read(rel) = file?(rel) ? File.read(abs(rel)) : nil

          # @return [Array<String>]
          def lines(rel) = read(rel).to_s.lines

          # @param pattern [String] a glob relative to the root
          # @return [Array<String>] matching repo-relative paths, sorted
          def glob(pattern)
            Dir.glob(abs(pattern)).map { |p| p.delete_prefix("#{@root}/") }
          end

          # The last commit's date: a rebuild of the same tree is then
          # byte-identical whatever day it runs.
          #
          # @return [String] YYYY-MM-DD
          def last_commit_date
            out, status = Open3.capture2("git", "-C", @root, "log", "-1", "--format=%cs", err: File::NULL)
            status.success? && !out.strip.empty? ? out.strip : Date.today.iso8601
          end
        end
      end
    end
  end
end
