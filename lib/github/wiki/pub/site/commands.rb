# frozen_string_literal: true

require "open3"
require "shellwords"

module Github
  module Wiki
    module Pub
      module Site
        # Runs the commands `from: [{command: ...}]` entries lift from, once
        # each, in the repository root. Off unless the config sets
        # `project.allow_commands: true`: a wiki config should not run code by
        # default.
        class Commands
          # @param root [String]
          # @param allowed [Boolean]
          def initialize(root:, allowed:)
            @root = root
            @allowed = allowed
            @cache = {}
          end

          # @param command [String]
          # @return [Document] the command's standard output
          # @raise [Error] when commands are not allowed, or the command fails
          def document(command)
            raise Error, "`#{command}` would run, but project.allow_commands is not true" unless @allowed

            @cache[command] ||= Document.new(run(command), "`#{command}`")
          end

          private

          def run(command)
            out, err, status = Open3.capture3(*Shellwords.split(command), chdir: @root)
            raise Error, "`#{command}` failed (#{status.exitstatus}): #{err.strip}" unless status.success?

            out
          rescue SystemCallError => e
            raise Error, "`#{command}` could not run: #{e.message}"
          end
        end
      end
    end
  end
end
