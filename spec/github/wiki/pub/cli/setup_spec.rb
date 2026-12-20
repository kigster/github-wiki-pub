# frozen_string_literal: true

# PATH holds only the fakes written below, so no real gwtc or npm is ever
# found, and `npm install -g` never runs for real. The fakes use only shell
# builtins and absolute paths, so they need nothing else on PATH.
RSpec.describe "gwp setup", type: :aruba do
  def fake(name, script)
    write_file("bin/#{name}", "#!/bin/sh\n#{script}\n")
    chmod(0o755, "bin/#{name}")
  end

  # An npm that records its arguments and, like the real one, puts gwtc on PATH.
  def working_npm
    fake("npm", <<~SH)
      echo "$@" > npm.args
      echo '#!/bin/sh' > bin/gwtc
      /bin/chmod 755 bin/gwtc
    SH
  end

  # ui.error draws a box and wraps its text, so compare words, not lines.
  def output = last_command_started.output.delete("│┌┐└┘─").split.join(" ")

  before do
    create_directory("bin")
    set_environment_variable("PATH", expand_path("bin"))
    delete_environment_variable("GWTC")
  end

  it "does nothing when gwtc is already on PATH", :aggregate_failures do
    fake("gwtc", "")
    working_npm
    run_command_and_stop("gwp setup")
    expect(output).to match(/gwtc is already installed/)
    expect(exist?("npm.args")).to be(false)
  end

  it "installs the package with npm and finds gwtc afterwards", :aggregate_failures do
    working_npm
    run_command_and_stop("gwp setup")
    expect(output).to match(/github-wikito-converter installed successfully/)
    expect(read("npm.args")).to eq(["install -g github-wikito-converter"])
  end

  context "when it cannot install" do
    def setup_fails_with(message)
      run_command_and_stop("gwp setup", fail_on_error: false)
      expect(last_command_started).to have_exit_status(1)
      expect(output).to match(message)
    end

    it "explains a missing npm", :aggregate_failures do
      setup_fails_with(/npm not found: install Node\.js and npm/)
    end

    it "reports npm's exit status", :aggregate_failures do
      fake("npm", "exit 3")
      setup_fails_with(/npm install -g github-wikito-converter failed \(exit 3\)/)
    end

    it "says so when npm succeeds but gwtc is still not on PATH", :aggregate_failures do
      fake("npm", "")
      setup_fails_with(/gwtc is not on PATH.*npm prefix -g/)
    end

    it "refuses to install over a custom GWTC that is not runnable", :aggregate_failures do
      working_npm
      set_environment_variable("GWTC", "custom/gwtc") # relative: a long absolute path wraps mid-word in the ui box
      setup_fails_with(/GWTC is set to "custom\/gwtc", which is not a runnable executable/)
      expect(exist?("npm.args")).to be(false)
    end

    it "says when npm was killed by a signal" do
      fake("npm", "kill -9 $$")
      setup_fails_with(/npm install -g github-wikito-converter was killed by signal 9/)
    end

    it "says when npm could not be started at all" do
      write_file("bin/npm", "#!/nonexistent/interpreter\n")
      chmod(0o755, "bin/npm")
      setup_fails_with(/npm install -g github-wikito-converter could not start npm/)
    end
  end

  context "when GWTC names the default gwtc, or nothing" do
    %w[gwtc].push("").each do |value|
      it "installs from npm for GWTC=#{value.inspect}" do
        working_npm
        set_environment_variable("GWTC", value)
        run_command_and_stop("gwp setup")
        expect(output).to match(/github-wikito-converter installed successfully/)
      end
    end
  end

  it "accepts the executable GWTC names", :aggregate_failures do
    fake("my-gwtc", "")
    set_environment_variable("GWTC", "bin/my-gwtc") # relative, as above
    run_command_and_stop("gwp setup")
    expect(output).to match(%r{bin/my-gwtc is already installed})
  end
end
