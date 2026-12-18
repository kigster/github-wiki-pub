# frozen_string_literal: true

require "tmpdir"

RSpec.describe Github::Wiki::Pub::Executable do
  let(:root) { Dir.mktmpdir }
  let(:first) { File.join(root, "first").tap { |dir| Dir.mkdir(dir) } }
  let(:second) { File.join(root, "second").tap { |dir| Dir.mkdir(dir) } }

  after { FileUtils.rm_rf(root) }

  def make(dir, name, mode)
    File.join(dir, name).tap do |path|
      File.write(path, "#!/bin/sh\n")
      File.chmod(mode, path)
    end
  end

  def search(*dirs) = dirs.join(File::PATH_SEPARATOR)

  describe "a bare name" do
    it "returns the match in the earliest PATH directory" do
      winner = make(first, "tool", 0o755)
      make(second, "tool", 0o755)
      expect(described_class.find("tool", search_path: search(first, second))).to eq(winner)
    end

    it "skips a match that is not executable and keeps searching" do
      make(first, "tool", 0o644)
      found = make(second, "tool", 0o755)
      expect(described_class.find("tool", search_path: search(first, second))).to eq(found)
    end

    it "skips a directory with the name and keeps searching" do
      Dir.mkdir(File.join(first, "tool"))
      found = make(second, "tool", 0o755)
      expect(described_class.find("tool", search_path: search(first, second))).to eq(found)
    end

    it "never probes the filesystem root for an empty PATH entry" do
      allow(File).to receive(:file?).and_call_original
      described_class.find("tool", search_path: search("", first))
      expect(File).not_to have_received(:file?).with("/tool")
    end

    it "returns nil when nothing matches" do
      make(first, "tool", 0o644)
      expect(described_class.find("tool", search_path: search(first, second))).to be_nil
    end

    it "skips empty PATH entries instead of reading them as the current directory" do
      make(first, "tool", 0o755)
      Dir.chdir(first) do
        expect(described_class.find("tool", search_path: search("", ""))).to be_nil
      end
    end
  end

  describe "a path" do
    it "is returned as given when it is an executable file" do
      path = make(first, "tool", 0o755)
      expect(described_class.find(path, search_path: "")).to eq(path)
    end

    it "is nil when it is not executable" do
      expect(described_class.find(make(first, "tool", 0o644), search_path: "")).to be_nil
    end

    it "is nil when it is a directory, even an executable one" do
      expect(described_class.find(first, search_path: "")).to be_nil
    end

    it "is nil when it does not exist, without searching PATH" do
      make(second, "tool", 0o755)
      expect(described_class.find(File.join(first, "tool"), search_path: second)).to be_nil
    end
  end

  it "keeps runnable? private" do
    expect(described_class).not_to respond_to(:runnable?)
  end
end
