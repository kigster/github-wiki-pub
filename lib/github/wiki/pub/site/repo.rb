# frozen_string_literal: true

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

          # The date of the newest commit that touched +paths+: a rebuild is
          # then byte-identical whatever day it runs, and committing the
          # generated wiki (left out through +exclude+) does not move it.
          # When no commit touched them yet, the newest commit outside
          # +exclude+.
          #
          # @param paths [Array<String>] repo-relative; none means every file
          # @param exclude [Array<String>] repo-relative paths that never count
          # @return [String] YYYY-MM-DD
          # @raise [Error] when git cannot say, rather than guess today's date
          def last_commit_date(paths = [], exclude: [])
            @dates ||= {}
            @dates[[paths, exclude]] ||= begin
              excluded = exclude.map { |p| ":(exclude,literal)#{p}" }
              date = commit_date(paths.map { |p| ":(literal)#{p}" } + excluded)
              date.empty? ? commit_date(excluded) : date
            end
          end

          private

          def commit_date(pathspec)
            out, err, status = Open3.capture3("git", "-C", @root, "log", "-1", "--format=%cs", "--", *pathspec)
            raise Error, "cannot date the wiki pages: git log failed in #{@root}: #{err.strip}" unless status.success?

            out.strip
          end
        end
      end
    end
  end
end
