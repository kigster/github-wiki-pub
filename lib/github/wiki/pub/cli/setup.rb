# frozen_string_literal: true

require "dry/cli/ui"

module Github
  module Wiki
    module Pub
      module CLI
        # Installs github-wikito-converter, which `wiki to-html` shells out to.
        class Setup < Command
          desc "Install github-wikito-converter (requires Node.js and npm)"

          def call(**)
            if system("/usr/bin/env bash -c 'command -V gwtc >/dev/null 2>&1'")
              ui.info "github-wikito-converter is already installed, great!"
              return true
            end

            ui.status "Installing the github-wikito-converter npm package..."
            exit 1 unless system("/usr/bin/env bash -c 'command -V npm >/dev/null 2>&1' || { echo 'npm not found, please install Node.js and npm.'; exit 1; }")
            result = system("npm install -g github-wikito-converter")
            if result
              ui.info "github-wikito-converter installed successfully."
            else
              ui.error "Failed to install github-wikito-converter."
              exit 1
            end
          end
        end
      end
    end
  end
end
