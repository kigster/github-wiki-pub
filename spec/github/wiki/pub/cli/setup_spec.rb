# frozen_string_literal: true

# PATH holds only bash and the fakes written below, so no real gwtc or npm is
# ever found, and `npm install -g` never runs for real.
RSpec.describe "gwp setup", type: :aruba do
  def fake(name, body)
    write_file("bin/#{name}", "#!/bin/sh\n#{body}\n")
    chmod(0o755, "bin/#{name}")
  end

  before do
    create_directory("bin")
    File.symlink("/bin/bash", expand_path("bin/bash"))
    set_environment_variable("PATH", expand_path("bin"))
  end

  it "does nothing when gwtc is already on PATH", :aggregate_failures do
    fake("gwtc", "exit 0")
    fake("npm", "touch npm.ran")
    run_command_and_stop("gwp setup")
    expect(last_command_started).to have_output(/already installed/)
    expect(exist?("npm.ran")).to be(false)
  end

  it "fails when npm is missing" do
    run_command_and_stop("gwp setup", fail_on_error: false)
    expect(last_command_started).to have_exit_status(1)
  end

  it "installs the package with npm", :aggregate_failures do
    fake("npm", 'echo "$@" > npm.args')
    run_command_and_stop("gwp setup")
    expect(last_command_started).to have_output(/installed successfully/)
    expect(read("npm.args")).to eq(["install -g github-wikito-converter"])
  end

  it "fails when npm cannot install it", :aggregate_failures do
    fake("npm", "exit 3")
    run_command_and_stop("gwp setup", fail_on_error: false)
    expect(last_command_started).to have_exit_status(1)
    expect(last_command_started).to have_output(/Failed to install/)
  end
end
