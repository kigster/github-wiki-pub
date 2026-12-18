# frozen_string_literal: true

require "tmpdir"

RSpec.describe Github::Wiki::Pub::Executable do
  around { |example| Dir.mktmpdir { |dir| @dir = dir and example.run } }

  def make(name, mode)
    File.join(@dir, name).tap do |path|
      File.write(path, "#!/bin/sh\n")
      File.chmod(mode, path)
    end
  end

  it "finds a bare name in the first PATH directory that has it" do
    path = make("tool", 0o755)
    expect(described_class.find("tool", search_path: ["/nonexistent", @dir].join(File::PATH_SEPARATOR))).to eq(path)
  end

  it "skips files that are not executable, and directories" do
    make("tool", 0o644)
    Dir.mkdir(File.join(@dir, "dir"))
    expect([described_class.find("tool", search_path: @dir), described_class.find("dir", search_path: @dir)]).to eq([nil, nil])
  end

  it "takes a path as given, only when it is executable", :aggregate_failures do
    expect(described_class.find(make("ok", 0o755), search_path: "")).to eq(File.join(@dir, "ok"))
    expect(described_class.find(make("no", 0o644), search_path: "")).to be_nil
    expect(described_class.find(File.join(@dir, "missing"), search_path: @dir)).to be_nil
  end
end
