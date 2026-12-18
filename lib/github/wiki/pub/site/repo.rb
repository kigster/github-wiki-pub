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
          # @return [String]
          attr_reader :root
          # @return [Array<String>] repo-relative directories that are never a source
          attr_reader :ignored

          # @param root [String] the repository root
          # @param ignore [Array<String>] directories whose files are never a
          #   source: the wiki's own output. #glob never lists them and
          #   #last_commit_date never counts them, so writing or committing
          #   the pages cannot change the next build. One outside the root is
          #   dropped.
          def initialize(root, ignore: [])
            @root = File.expand_path(root)
            @ignored = ignore.filter_map { |dir| relative(dir) }.uniq
            @dates = {}
          end

          # Every read goes through here, so a config cannot lift `../../.env`
          # or `/etc/hosts` into a page that publish then pushes.
          #
          # @param rel [String] a path or glob, relative to the root
          # @return [String] the absolute path
          # @raise [Error] when it leads outside the repository
          def abs(rel)
            full = File.expand_path(rel, @root)
            return full if full == @root || full.start_with?("#{@root}/")

            raise Error, "#{rel} is outside the repository #{@root}"
          end

          def exist?(rel) = File.exist?(abs(rel))
          def file?(rel) = File.file?(abs(rel))

          # @return [String, nil] the file's text, or nil when it is missing
          def read(rel) = file?(rel) ? File.read(abs(rel)) : nil

          # @return [Array<String>]
          def lines(rel) = read(rel).to_s.lines

          # @param pattern [String] a glob relative to the root
          # @return [Array<String>] matching repo-relative paths, sorted
          def glob(pattern)
            Dir.glob(abs(pattern)).map { |p| p.delete_prefix("#{@root}/") }.reject { |p| ignored?(p) }
          end

          # @param rel [String] a repo-relative path
          def ignored?(rel) = @ignored.any? { |dir| rel == dir || rel.start_with?("#{dir}/") }

          # The date of the newest commit that touched +paths+: a rebuild is
          # then byte-identical whatever day it runs, and committing the
          # generated wiki (an ignored directory) does not move it. When no
          # commit touched them yet, the newest commit outside the ignored
          # directories.
          #
          # @param paths [Array<String>] repo-relative; none means every file
          # @return [String] YYYY-MM-DD
          # @raise [Error] when git cannot say, rather than guess today's date
          def last_commit_date(paths = [])
            @dates[paths.sort] ||= begin
              excluded = @ignored.map { |p| ":(exclude,literal)#{p}" }
              date = commit_date(paths.map { |p| ":(literal)#{p}" } + excluded)
              date.empty? ? commit_date(excluded) : date
            end
          end

          private

          # @return [String, nil] +dir+ relative to the root, nil when outside it
          def relative(dir)
            full = File.expand_path(dir, @root)
            full.delete_prefix("#{@root}/") if full.start_with?("#{@root}/")
          end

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
