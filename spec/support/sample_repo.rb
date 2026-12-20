# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

# A small repository on disk, committed at a fixed date, that uses every page
# type the wiki config knows. Specs build the real thing rather than doubles:
# the code under test is file and git handling.
module SampleRepo
  DATE = "2026-01-02T03:04:05Z"

  FILES = {
    "README.md" => <<~MD,
      # Widget Works

      Widget Works makes widgets. It is a fixture.

      ## Install

      ```bash
      # not a heading
      gem install widget
      ```

      ## Usage

      Read the [guide](docs/guide.md), see ![logo](docs/img/logo.png), or the [`spec`](docs/guide.md#top).
      The syntax `[text](A)` is an example, and [gone](missing.md) is broken. See <https://example.com>.

      ### Deeper

      Nested under usage.

      ## Removed Later
      <!-- this comment is dropped -->
      Still here.
    MD
    "widget.gemspec" => <<~RUBY,
      Gem::Specification.new do |spec|
        spec.name = "widget"
        spec.summary = "Makes widgets for the fixture"
        spec.homepage = "https://github.com/acme/widget"
      end
    RUBY
    "docs/guide.md" => "# Guide\n\nBack to the [readme](../README.md).\n\n## Steps\n\nDo it.\n",
    "docs/decisions/decisions-on-alpha.md" => "# Decisions on alpha\n\nAlpha was chosen. Because.\n\n## A1\n\nYes.\n",
    "docs/decisions/decisions-on-beta.md" => "# Decisions on beta\n\n> [!NOTE]\n> callout\n\nBeta | pipes.\n",
    "docs/img/logo.png" => "png",
    "docs/orphan.md" => "# Orphan\n\nOn no page.\n",
    "docs/architecture/widget.md" => "# Widget\n\n```mermaid\nclassDiagram\n  class Widget\n```\n\n- [Widget::Core](widget-core.md)\n",
    "docs/architecture/widget-core.md" => "# Widget::Core\n\n<!-- generated -->\n```mermaid\nclassDiagram\n  class Core\n```\n",
    "docs/architecture/widget-stray.md" => "# Widget::Stray\n\n```mermaid\nclassDiagram\n```\n",
    "docs/architecture/before/widget-core.md" => "# Widget::Core\n\n```mermaid\nclassDiagram\n  class OldCore\n```\n",
    "lib/widget/core.rb" => "module Widget\n  # The core of it all.\n  # Second line | with a pipe.\n  module Core\n  end\nend\n",
    "lib/widget/core/part.rb" => "# part\n",
    "agents/alpha.md" => "---\nname: alpha\ndescription: Does alpha things. Then more.\nhandles: [new, planned]\n---\n# Alpha\n",
    "agents/beta.md" => "---\nname: beta\ndescription: Does beta.\nhandles: done\n---\n# Beta\n",
    "agents/notes.md" => "# No frontmatter\n",
    "justfile" => <<~JUST,
      alias t := test

      # Run the tests
      [group('dev')]
      test *args:
          rspec {{args}}

      [private]
      hidden:
          true

      _helper:
          true

      lint:
          rubocop
    JUST
    ".circleci/config.yml" => <<~YAML,
      version: 2.1
      jobs:
        test:
          steps:
            - checkout
            - run: { name: Run tests, command: rspec }
            - run: bundle exec rubocop
            - save_cache: { key: deps }
            - store_artifacts: { path: coverage }
            - attach_workspace: {}
            - custom
        deploy:
          steps:
            - run: { command: "cap deploy\\nmore" }
      workflows:
        main:
          jobs:
            - test
            - deploy: { requires: [test] }
    YAML
    ".github/workflows/ci.yml" => <<~YAML,
      on: push
      jobs:
        build:
          steps:
            - uses: actions/checkout@v4
            - name: Test
              run: rspec
            - run: |
                echo one
                echo two
        release:
          needs: build
          steps: []
    YAML
    ".github/workflows/broken.yml" => "jobs: [unclosed\n",
    "docs/renderers.rb" => <<~RUBY,
      Github::Wiki::Pub.renderer(:greeting) do |cfg, site|
        "Hello from \#{cfg['title']}, \#{site.source(site.cite('widget.gemspec'))}"
      end
    RUBY
    "docs/wiki.yml" => <<~YAML
      project:
        name: widget
        title: Widget Works
        tagline: Makes widgets.
        repo: https://github.com/acme/widget.git
        ref: main
        out: wiki
      renderers: docs/renderers.rb
      home:
        intro: Start here.
        from:
          - { file: README.md, preamble: true }
      sidebar: { depth: 2 }
      drift:
        uncovered: "docs/**/*.md"
        exempt: [docs/architecture/before/*.md]
      pages:
        - title: Overview
          purpose: What it is.
          intro: Read on.
          from:
            - { file: README.md, section: Install }
            - { file: README.md, section: Usage, title: How to use it }
            - { file: README.md, section: Usage, heading: false }
            - { file: README.md, section: Removed Later }
            - { file: README.md, section: Not There }
            - { file: README.md, whole: true, title: Everything }
            - { file: nope.md, section: X }
        - title: User Guide
          parent: Overview
          from:
            - { file: docs/guide.md, whole: true }
        - title: Decisions
          sidebar: false
          collection: { glob: "docs/decisions/*.md" }
        - title: Picked
          parent: Decisions
          collection: { files: [docs/decisions/decisions-on-beta.md] }
        - title: Agents
          frontmatter_table:
            glob: "agents/*.md"
            columns:
              - { key: name, as: link }
              - { key: description, as: summary }
              - handles
              - { key: name, label: Plain }
        - title: Architecture
          diagrams:
            glob: "docs/architecture/widget*.md"
            names: [Widget, Widget::Core, Widget::Ghost]
            doc_comment: ["lib/{snake}.rb", "lib/widget/{snake}.rb"]
            source_files: "lib/{snake}/**/*.rb"
            compare: { dir: docs/architecture/before, label: Before }
        - title: Development
          justfile: [justfile]
          ci: [.circleci/config.yml, ".github/workflows/*.yml"]
        - title: Custom
          renderer: greeting
        - title: Drift
          drift: true
    YAML
  }.freeze

  module_function

  # @param root [String]
  # @param files [Hash{String => String, nil}] merged over FILES; nil removes one
  # @return [String] root
  def create(root, files: {})
    FILES.merge(files).compact.each do |path, text|
      full = File.join(root, path)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, text)
    end
    git(root, "init", "--quiet", "--initial-branch", "main")
    commit(root)
    root
  end

  def commit(root, date: DATE)
    git(root, "add", "--all", date:)
    git(root, "-c", "user.name=Spec", "-c", "user.email=spec@example.com", "commit", "--quiet", "--allow-empty", "-m", "fixture", date:)
  end

  def git(root, *args, date: DATE)
    env = { "GIT_COMMITTER_DATE" => date, "GIT_AUTHOR_DATE" => date }
    out, status = Open3.capture2e(env, "git", "-C", root, *args)
    raise "git #{args.join(' ')}: #{out}" unless status.success?

    out
  end
end

RSpec.shared_context "with a sample repo" do
  let(:files) { {} }
  let(:root) { SampleRepo.create(@sample_dir, files:) }

  around do |example|
    Dir.mktmpdir("gwp-sample") do |dir|
      @sample_dir = File.realpath(dir)
      Github::Wiki::Pub::Site::Plugins.reset!
      example.run
    end
  end
end
