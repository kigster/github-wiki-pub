# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      # Finds an executable the way a shell would, without starting one.
      module Executable
        module_function

        # Searches PATH in order and returns the first regular, executable file;
        # a match that is not one is skipped and the search goes on. Empty PATH
        # entries are skipped rather than read as the current directory.
        #
        # @param name [String] a bare command name, or a path to one
        # @param search_path [String] directories separated by File::PATH_SEPARATOR
        # @return [String, nil] the executable's path, or nil when there is none
        def find(name, search_path: ENV.fetch("PATH", ""))
          return (runnable?(name) ? name : nil) if name.include?(File::SEPARATOR)

          search_path.split(File::PATH_SEPARATOR)
                     .reject(&:empty?)
                     .map { |dir| File.join(dir, name) }
                     .find { |candidate| runnable?(candidate) }
        end

        # @param path [String]
        # @return [Boolean] true for a regular file this process may execute
        def runnable?(path) = File.file?(path) && File.executable?(path)
        private_class_method :runnable?
      end
    end
  end
end
