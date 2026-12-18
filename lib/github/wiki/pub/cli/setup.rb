# frozen_string_literal: true

require "dry/cli/ui"

module Github
  module Wiki
    module Pub
      module CLI
        # Installs github-wikito-converter, which `wiki to-html` shells out to.
        # Honours GWTC the way `wiki to-html` does: when it names a custom
        # executable that is not runnable, installing the npm package (which
        # provides `gwtc`) would not help, so setup refuses.
        class Setup < Command
          desc "Install github-wikito-converter (requires Node.js and npm)"

          def call(**)
            gwtc = Gwtc.new
            return ui.info("#{gwtc.executable} is already installed, great!") if gwtc.available?

            refuse_custom_gwtc(gwtc) if gwtc.custom?
            refuse_without_npm unless Executable.find("npm")

            install
            verify_installed(gwtc)
          end

          private

          def refuse_custom_gwtc(gwtc)
            fail_with "GWTC is set to #{gwtc.executable.inspect}, which is not a runnable executable; " \
                      "fix GWTC, or unset it to install #{Gwtc::PACKAGE} from npm."
          end

          def refuse_without_npm
            fail_with "npm not found: install Node.js and npm, then run gwp setup again."
          end

          def install
            ui.status "Installing the #{Gwtc::PACKAGE} npm package..."
            ran = system("npm", "install", "-g", Gwtc::PACKAGE)
            return if ran

            fail_with "npm install -g #{Gwtc::PACKAGE} #{npm_failure(ran, Process.last_status)}."
          end

          # system returns nil when npm could not be started at all, and false
          # when it ran and failed; a process killed by a signal has no exit status.
          def npm_failure(ran, status)
            return "could not start npm" if ran.nil?
            return "was killed by signal #{status.termsig}" if status&.signaled?

            "failed (exit #{status&.exitstatus}); see npm's output above"
          end

          def verify_installed(gwtc)
            unless gwtc.available?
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
