# frozen_string_literal: true

require "dry/cli/ui"

module Github
  module Wiki
    module Pub
      module CLI
        # Installs github-wikito-converter, which `wiki to-html` shells out to.
        # Honours GWTC the way `wiki to-html` does: when it names an executable
        # that is missing, installing the npm package would not help.
        class Setup < Command
          desc "Install github-wikito-converter (requires Node.js and npm)"

          def call(**)
            gwtc = Gwtc.new
            return already_installed(gwtc) if gwtc.available?

            refuse_custom_gwtc(gwtc) if ENV.key?("GWTC")
            refuse_without_npm unless Executable.find("npm")

            install
            verify_installed
          end

          private

          def already_installed(gwtc)
            ui.info "#{gwtc.executable} is already installed, great!"
          end

          def refuse_custom_gwtc(gwtc)
            fail_with "GWTC is set to #{gwtc.executable}, which is not an executable; " \
                      "fix GWTC, or unset it to install #{Gwtc::PACKAGE} from npm."
          end

          def refuse_without_npm
            fail_with "npm not found: install Node.js and npm, then run gwp setup again."
          end

          def install
            ui.status "Installing the #{Gwtc::PACKAGE} npm package..."
            return if system("npm", "install", "-g", Gwtc::PACKAGE)

            fail_with "npm install -g #{Gwtc::PACKAGE} failed (exit #{Process.last_status&.exitstatus}); see npm's output above."
          end

          def verify_installed
            unless Gwtc.new.available?
              fail_with "#{Gwtc::PACKAGE} installed, but gwtc is not on PATH; " \
                        "add npm's global bin directory (see: npm prefix -g) to PATH."
            end

            ui.info "#{Gwtc::PACKAGE} installed successfully."
          end

          def fail_with(message)
            ui.error message
            exit 1
          end
        end
      end
    end
  end
end
