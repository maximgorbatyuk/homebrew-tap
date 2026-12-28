class MarinaTheReviewer < Formula
  desc "Prepare and validate AI code and architecture reviews"
  homepage "https://github.com/maximgorbatyuk/marina-the-reviewer"
  url "https://github.com/maximgorbatyuk/marina-the-reviewer/releases/download/v0.3.16/marina-the-reviewer_0.3.16_source.tar.gz"
  sha256 "738a6101cc490e9fbf9d39a8f39bd2ba32ff465efb3ddd692a8f7ca9d8e2779e"
  license "MIT"

  depends_on "go" => :build
  depends_on "git"

  def install
    buildinfo = "github.com/maximgorbatyuk/marina-the-reviewer/internal/buildinfo"
    ldflags = "-s -w -X #{buildinfo}.Channel=production -X #{buildinfo}.Version=#{version} -X #{buildinfo}.Commit=4be259a01779087bfb8ceeb7e0011176f31c6310"
    system "go", "build", *std_go_args(output: bin/"marinadoreview", ldflags: ldflags), "./cmd/marinadoreview"
  end

  test do
    identity = JSON.parse(shell_output("#{bin}/marinadoreview --version --json"))
    assert_equal "marina-the-reviewer", identity.fetch("tool")
    assert_equal version.to_s, identity.fetch("version")
    assert_match "Run without arguments", shell_output("#{bin}/marinadoreview --help")
    usage = JSON.parse(shell_output("#{bin}/marinadoreview usage --period 7d --json"))
    assert_equal 7, usage.fetch("periods").first.fetch("days")
    assert_equal 90, usage.fetch("retentionDays")
    assert_equal 0, usage.fetch("periods").first.fetch("reviews").fetch("total")
    assert_match "marina-the-reviewer", shell_output("#{bin}/marinadoreview capabilities --json")
    mkdir "repo" do
      system "git", "init", "--initial-branch=dev"
      (testpath/"repo/main.go").write("package main\nfunc main() {}\n")
      system "git", "add", "main.go"
      system "git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "commit", "-m", "base"
      (testpath/"repo/main.go").atomic_write("package main\nfunc main() { println(1) }\n")
      system "git", "add", "main.go"
      system "git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "commit", "-m", "head"
      system bin/"marinadoreview", "prepare", "--repo", ".", "--base", "HEAD~1", "--head", "HEAD",
             "--output", "snapshot.json"
      assert_path_exists testpath/"repo/snapshot.json"
      system bin/"marinadoreview", "plan", "--input", "snapshot.json", "--base-url", "http://127.0.0.1:1",
             "--model", "offline-test", "--no-fallback", "--output", "plan.json"
      batch = JSON.parse((testpath/"repo/plan.json").read).fetch("prepared").fetch("batches").first
      (testpath/"repo/batch.json").write(JSON.generate(batch))
      ids = batch.fetch("input").fetch("batch").fetch("blocks").map { |block| block.fetch("id") }
      model = { checkedBlockIds: ids, findings: [], strengths: [], unconfirmedDependencies: [] }
      (testpath/"repo/model.json").write(JSON.generate(model))
      system bin/"marinadoreview", "validate", "--input", "batch.json", "--model-output", "model.json",
             "--format", "marina-v3", "--output", "validated.json"
      assert_equal true, JSON.parse((testpath/"repo/validated.json").read).fetch("isComplete")
    end
  end
end
