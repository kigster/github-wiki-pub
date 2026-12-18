# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      # Finds an executable the way a shell would, without starting one.
      module Executable
        module_function

        # @param name [String] a bare command name, or a path to one
        # @param search_path [String] directories separated by File::PATH_SEPARATOR
        # @return [String, nil] the executable's path, or nil when there is none
        def find(name, search_path: ENV.fetch("PATH", ""))
          return (runnable?(name) ? name : nil) if name.include?(File::SEPARATOR)

          search_path.split(File::PATH_SEPARATOR)
                     .map { |dir| File.join(dir, name) }
                     .find { |candidate| runnable?(candidate) }
        end

        def runnable?(path) = File.file?(path) && File.executable?(path)
      end
    end
  end
end
