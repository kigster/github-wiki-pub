# frozen_string_literal: true

RSpec.describe Github::Wiki::Pub::Site::Repo do
  include_context "with a sample repo"

  subject(:repo) { described_class.new(root) }

  let(:ignoring) { described_class.new(root, ignore: ["wiki", "/elsewhere"]) }

  describe "#last_commit_date" do
    before do
      root
      FileUtils.mkdir_p(File.join(root, "wiki"))
      File.write(File.join(root, "wiki", "Home.md"), "generated\n")
      SampleRepo.commit(root, date: "2030-05-06T07:08:09Z")
    end

    it "leaves out the directories it ignores", :aggregate_failures do
      expect(repo.last_commit_date).to eq("2030-05-06")
      expect(ignoring.last_commit_date).to eq("2026-01-02")
    end

    it "never globs an ignored directory, and drops one outside the root", :aggregate_failures do
      expect(repo.glob("**/Home.md")).to eq(["wiki/Home.md"])
      expect(ignoring.glob("**/Home.md")).to be_empty
      expect(ignoring.ignored).to eq(["wiki"])
    end

    it "dates only the paths it is given" do
      expect(repo.last_commit_date(["README.md"])).to eq("2026-01-02")
    end

    it "takes the newest commit outside the excluded paths for paths no commit touched yet", :aggregate_failures do
      expect(repo.last_commit_date(["not-committed.md"])).to eq("2030-05-06")
      expect(ignoring.last_commit_date(["not-committed.md"])).to eq("2026-01-02")
    end
  end
end
