# frozen_string_literal: true

RSpec.describe "gwp wiki init, generate, check and publish", type: :aruba do
  let(:repo) { SampleRepo.create(expand_path("repo")) }

  before do
    Github::Wiki::Pub::Site::Plugins.reset!
    repo
  end

  describe "generate" do
    it "writes the pages and lists the source problems", :aggregate_failures do
      run_command_and_stop("gwp wiki generate --root repo --no-format")
      expect(last_command_started).to have_output_on_stdout(%r{\A16 pages written to .*repo/wiki$})
      expect(last_command_started).to have_output_on_stderr(/4 problems in the sources:\n  - linked path does not exist: missing\.md/)
    end

    it "writes wiki-style links elsewhere" do
      run_command_and_stop("gwp wiki generate --root repo --out ../out --link-style wiki --no-format")
      expect(File.read(expand_path("out/Overview.md"))).to include("[guide](User-Guide)")
    end

    it "says when mdformat cannot run, rather than formatting on some machines only" do
      allow(Open3).to receive(:capture2e).and_call_original
      allow(Open3).to receive(:capture2e).with("mdformat", "--version").and_raise(Errno::ENOENT)
      run_command_and_stop("gwp wiki generate --root repo")
      expect(last_command_started).to have_output_on_stderr(/mdformat with its GFM plugin \(mdformat-gfm\) is not installed: pages were written unformatted/)
    end

    it "fails clearly without a config" do
      run_command_and_stop("gwp wiki generate --root repo --config nope.yml", fail_on_error: false)
      expect(last_command_started).to have_exit_status(1).and have_output_on_stderr(/error: no wiki config at nope.yml/)
    end
  end

  describe "check" do
    it "passes when current, and names stale pages when not", :aggregate_failures do
      run_command_and_stop("gwp wiki generate --root repo --no-format")
      run_command_and_stop("gwp wiki check --root repo --no-format")
      expect(last_command_started).to have_output_on_stdout(/wiki is current: 16 pages/)

      File.write(File.join(repo, "docs/guide.md"), "# Guide\n\nChanged.\n")
      run_command_and_stop("gwp wiki check --root repo --no-format", fail_on_error: false)
      expect(last_command_started).to have_exit_status(1)
      expect(last_command_started).to have_output_on_stderr(/wiki is stale, run `gwp wiki generate`:\n  - User-Guide\.md/)
    end
  end

  describe "publish" do
    let(:bare) { expand_path("wiki.git") }

    before { SampleRepo.git(expand_path("."), "init", "--quiet", "--bare", bare) }

    it "pushes, then says it is current", :aggregate_failures do
      run_command_and_stop("gwp wiki publish --root repo --remote #{bare} --no-format")
      expect(last_command_started).to have_output_on_stdout(/wiki\.git: pushed \h+ \(16 pages\)/)
      run_command_and_stop("gwp wiki publish --root repo --remote #{bare} --no-format")
      expect(last_command_started).to have_output_on_stdout(/wiki\.git: already current, 16 pages/)
    end

    it "pushes nothing on a dry run" do
      run_command_and_stop("gwp wiki publish --root repo --remote #{bare} -n --no-format")
      expect(last_command_started).to have_output_on_stdout(/would push \h+ \(16 pages, dry run\)/)
    end
  end

  describe "init" do
    before { File.delete(File.join(repo, "docs/wiki.yml")) }

    it "prints a draft on a dry run, and writes nothing", :aggregate_failures do
      run_command_and_stop("gwp wiki init --root repo -n")
      expect(last_command_started).to have_output_on_stdout(/project:\n  name: "widget"/)
      expect(File).not_to exist(File.join(repo, "docs/wiki.yml"))
    end

    it "leaves an existing config untouched when it refuses" do
      File.write(File.join(repo, "docs/wiki.yml"), "# mine\n")
      run_command_and_stop("gwp wiki init --root repo", fail_on_error: false)
      expect(File.read(File.join(repo, "docs/wiki.yml"))).to eq("# mine\n")
    end

    it "writes the draft once, and replaces it only when asked", :aggregate_failures do
      run_command_and_stop("gwp wiki init --root repo")
      expect(last_command_started).to have_output_on_stdout(/docs\/wiki.yml drafted: edit it, then run `gwp wiki generate`/)
      run_command_and_stop("gwp wiki init --root repo", fail_on_error: false)
      expect(last_command_started).to have_output_on_stderr(/already exists; pass --overwrite/)
      run_command_and_stop("gwp wiki init --root repo --overwrite")
      expect(last_command_started).to be_successfully_executed
    end
  end
end
