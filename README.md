# github-wiki-pub

![Coverage](docs/badges/coverage_badge.svg)

Generates a GitHub wiki from the repository it documents, publishes it, and exports it as a single HTML document that reads well.

A wiki exported from markdown to HTML loses what GitHub renders for you: `> [!NOTE]` admonitions arrive as plain quotes with a literal `[!NOTE]`, mermaid diagrams arrive as highlighted source code, and each page carries its title twice. `github-wiki-pub` fixes the export in place. It is for whoever publishes the wiki, a person or an agent, and it is safe to run any number of times on the same file.

The wiki is never written by hand. One file, `docs/wiki.yml`, names every page, its place in the tree and the sources it is built from; `gwp wiki generate` lifts those sections verbatim and links each page back to them. It replaces the `bin/wiki-gen` and `bin/wiki-publish` scripts of `equilibris-atlas`, whose copies in this repository's `bin/` are kept for reference and are not part of the gem.

## Latest Release: Backwards Compatibility

> [!WARNING]
>
> <details>
> <summary><h4>Breaking changes between 0.1.0 → 0.2.0</h4></summary>
>
> **Breaking changes between 0.1.0 → 0.2.0**
>
> - `clean-html` no longer installs the gwtc converter. In 0.1.0 it ran `npm install -g github-wikito-converter` whenever gwtc was missing, although cleaning never uses gwtc. `wiki to-html` does need it: install it once with `gwp setup`.
> - An empty `GWTC` counts as unset in every command, so `gwtc` runs; 0.1.0 tried to run an empty executable name.
> - `wiki to-html` with a custom `GWTC` that is not runnable fails with an error naming `GWTC`, not the install hint.
> - `gwp setup` refuses to install when `GWTC` names a custom executable (anything but `gwtc`) that is not runnable, since the npm package only provides `gwtc`.
> - `gwp setup` exits 1 when `npm install -g` succeeds but `gwtc` is still not on `PATH`; 0.1.0 reported success.
> - Ctrl-C prints `interrupted` and exits 130 through the injected kernel, without a backtrace. `Launcher#execute!` no longer lets `Interrupt` escape, so code embedding `Launcher` sees status 130 instead of the exception.
> - `Github::Wiki::Pub::CLI::BaseCommand` is removed; commands inherit `CLI::Command`.
>
> </details>

## Installation

Requires Ruby 4.0 or later.

```bash
gem install github-wiki-pub
```

`wiki to-html` also needs Node and the converter, see below.

## Commands

The executable is installed twice, as `github-wiki-pub` and as the shorter `gwp`.

```text
gwp wiki init [--dry-run]                          # draft docs/wiki.yml from the repository
gwp wiki generate [-o DIR]                         # build the pages docs/wiki.yml declares into wiki/
gwp wiki check                                     # exit 1 when wiki/ is stale (for CI)
gwp wiki publish [--dry-run]                       # build and push to the repository's GitHub wiki
gwp wiki to-html WIKI_DIR [-o FILE.html] [OPTIONS]   # render a markdown wiki to one HTML file, then clean it
gwp clean-html FILES... [OPTIONS]                  # clean wiki HTML exports
gwp version                                        # print the version (also -V, --version)
gwp completion bash|zsh                            # print a shell completion script
gwp setup                                          # install the gwtc converter with npm (also -s)
```

### `wiki init`, `generate`, `check`, `publish`

```bash
gwp wiki init                 # writes docs/wiki.yml; edit it
gwp wiki generate             # writes wiki/*.md, links ending in .md, browsable in the repository
gwp wiki check                # in CI: fails when wiki/ no longer matches the sources
gwp wiki publish --dry-run    # builds with wiki links, commits in a throwaway clone of <repo>.wiki.git
gwp wiki publish              # ...and pushes
```

`init` reads the top-level manifest (`*.gemspec`, `Cargo.toml`, `package.json`, `pyproject.toml`, `go.mod`, `mix.exs`, `config/application.rb`) and the README for the project's name, title, tagline and URL, then groups the repository's markdown by directory. Dense directories become pages; tests, fixtures, recordings and frozen copies (`before/`, `archive/`) are written commented out, each with the reason. Every guess names its source in a comment.

Every page is stamped with the date of the newest commit to its own sources, and the footer with the newest commit to any of them; never the date it was built. The wiki's output directory never counts as a source, so committing the pages does not move a date. `check` compares pages with their stamps (dates and the gem's version, and in the footer only what `{date}` produced) masked, so it gives the same answer on any day, after a gem upgrade, and when sources and pages land in one commit. A side effect: pages generated before a commit carry the previous commit's date, so the stamps in the committed `wiki/` trail by one commit; `publish` builds from the pushed history, so the live wiki's dates are current. When git cannot answer (not a repository, no commit yet), `generate` fails rather than guess. In a shallow clone, a source older than the clone is dated by the clone's oldest commit: fetch the full history before `publish` if the dates matter. Each generated file starts with a marker line, and only files that start with it (or with the marker of the `bin/wiki-gen` script this gem replaces) are ever deleted, so pages written by hand in the wiki survive `publish`. GitHub creates a wiki's repository only once its first page is saved in the web UI; `publish` says so when it cannot clone one (with `--remote`, it names that remote instead).

`generate`, `check` and `publish` run mdformat only when `mdformat --version` lists its GFM plugin (`mdformat-gfm`, or `mdformat_gfm` in older releases), because a bare mdformat escapes every `|` in a table. When mdformat is missing they say so on stderr, since pages built with and without it differ; when it fails, they fail. `--no-format` skips it.

### Wiki config

```yaml
project:
  name: widget
  title: Widget Works               # default: the name, titleized
  tagline: Makes widgets.
  repo: https://github.com/acme/widget
  ref: main                         # source links point at this ref
  out: wiki
  allow_commands: false             # true lets `from:` lift from a command's output
renderers: docs/wiki_renderers.rb   # optional: project code that draws page bodies
home:
  intro: Start here.
  from: [{ file: README.md, preamble: true }]
sidebar: { depth: 3 }
footer: "Generated from [{title}]({repo}) at the commit of {date}."
drift:
  uncovered: "docs/**/*.md"         # every one of these should be on some page
  exempt: [docs/badges/**]
pages:
  - title: Overview
    purpose: One line under the heading, and on Home.
    intro: Free text before the lifted sections.
    from:
      - { file: README.md, preamble: true }              # between the H1 and the first H2
      - { file: README.md, section: Install }            # a heading and its body
      - { file: README.md, section: Usage, title: How to use it }
      - { file: README.md, section: Usage, heading: false }
      - { file: docs/guide.md, whole: true }             # everything after the H1; the file now links here
      - { command: bundle exec mytool docs, section: Rules }
  - title: Decisions
    parent: Overview                # nests the page; parents must exist
    sidebar: false                  # keep its children out of _Sidebar
    collection: { glob: "docs/decisions/*.md", exclude: [docs/decisions/draft-*.md] }
  - title: Agents
    frontmatter_table:
      glob: "agents/*.md"
      columns: [{ key: name, as: link }, { key: description, as: summary }, handles]
  - title: Architecture
    diagrams:
      glob: "docs/architecture/widget*.md"
      names: [Widget, Widget::Core]  # each file's H1, minus prefix:
      prefix: ""
      doc_comment: ["lib/{snake}.rb"]
      source_files: "lib/{snake}/**/*.rb"
      compare: { dir: docs/architecture/before, label: Before the refactor }
  - title: Development
    justfile: [justfile]
    ci: [.circleci/config.yml, ".github/workflows/*.yml"]
  - title: States
    renderer: states                # registered in the renderers file
  - title: Documentation Drift
    drift: true
```

The config is checked before any page is built, and every mistake is listed at once: an unknown key at any level (`page:` for `pages:`), a value of the wrong shape, a config with no pages, a parent that no page has as its title, and parents that loop. YAML anchors and aliases are allowed. Every path and glob in it is read relative to the repository root, and one that leads outside it (`../.env`, `/etc/hosts`) is an error, so `publish` cannot push a file from elsewhere on the machine.

A page may combine several of `from`, `collection`, `frontmatter_table`, `diagrams`, `justfile`, `ci` and `renderer`; they render in that order. Links in lifted markdown resolve against the source file's own directory: a link to a file that is a whole page becomes a wiki link, an image becomes a raw URL, anything else a blob URL at `ref`. A missing section, file or link target, a glob that matches no file, and frontmatter that does not parse are printed after the build and listed on the drift page. The output directory (`out`, or `--out`) is never read as a source: no glob lists its files, so a wiki generated under `docs/` neither reports itself as uncovered nor changes on a second `generate`.

A `command:` entry is split into words the way a shell would, then run without a shell: `|`, `&&` and `>` reach the command as plain arguments.

A renderers file is ordinary Ruby that the build loads, as trusted as a Rakefile:

```ruby
Github::Wiki::Pub.renderer(:states) do |cfg, site|
  site.cite("lib/widget/states.rb")   # listed under the page's Sources
  "| State | Meaning |\n| --- | --- |\n| new | just made |\n"
end
```

`site` offers `repo`, `doc(path)`, `cite(path)`, `source(path)`, `page_link(title)`, `lift(entry, document, label:)`, `lift_entry(entry)`, `page(title, parent:) { body }`, `later { }` and `problem(message)`.

### `wiki to-html`

```bash
gwp wiki to-html ./wiki -o docs/wiki-app.html -t "Example App"
```

Renders the wiki with [github-wikito-converter](https://github.com/yakivmospan/github-wikito-converter) (`gwtc`), then runs every `clean-html` step on the result. It needs Node and the converter, which `gwp setup` installs:

```bash
gwp setup    # npm install -g github-wikito-converter, then checks that gwtc is on PATH
```

`gwp setup` does nothing when the converter is already there. When `GWTC` names a custom executable (anything but `gwtc`) that is not runnable, it refuses to install, since the npm package only provides `gwtc`; an empty `GWTC` counts as unset.

Set `GWTC` to run a different `gwtc` executable. The converter's own flags pass straight through:

| Option                           | Default              | gwtc flag                 |
| :------------------------------- | :------------------- | :------------------------ |
| `-t`, `--title`                  | `Documentation`      | `--title`                 |
| `--toc`                          | gwtc's `_Sidebar.md` | `--toc`                   |
| `--toc-title`                    | `Table of contents`  | `--toctitle`              |
| `--toc-level`                    | `3`                  | `--toc-level`             |
| `--footer`                       |                      | `--footer`                |
| `--logo-img`                     |                      | `--logo-img`              |
| `--css`                          |                      | `--css`                   |
| `--highlight-theme`              | `github`             | `--highlight-theme`       |
| `-d`, `--disable-inline-assets`  | off                  | `--disable-inline-assets` |
| `-v`, `--verbose`                | off                  | `--verbose`, and shows gwtc's own output |

`-o FILE.html` (default `documentation.html`) becomes gwtc's `--output` directory and `--file-name`, and the directory is created first: gwtc writes nothing, and still exits 0, when it is missing. `--no-clean` keeps gwtc's output as it is, `-n` prints the gwtc command without running it, and every `clean-html` layout and step flag below applies here too. PDF output is not offered.

### `clean-html`

```bash
github-wiki-pub clean-html wiki-app.html wiki-atlas.html
```

It does four things, each of which can be turned off:

| Step                                                                                      | Off switch            |
| :---------------------------------------------------------------------------------------- | :-------------------- |
| `> [!NOTE]`, `TIP`, `IMPORTANT`, `WARNING`, `CAUTION` become colored callouts with Font Awesome icons | `--no-admonitions`    |
| Mermaid code blocks become `<pre class="mermaid">`, and the mermaid script is loaded once | `--no-mermaid`        |
| The duplicated `<h1>` without an `id` is removed from each page                           | `--no-dedupe-headers` |
| The base font, page width, navigation width and content padding are set. Below 992px wide, content takes the full width and the sidebar becomes a dropdown under the hamburger button, driven by a small inline script | `--no-styles`         |

| Option                      | Default  | Meaning                                                |
| :-------------------------- | :------- | :----------------------------------------------------- |
| `-w`, `--page-width`        | `95`     | Page width, in % of the browser                        |
| `-N`, `--nav-width`         | `20`     | Navigation bar width, in % of the page                 |
| `-p`, `--content-padding`   | `30`     | Left padding of the content pane, in px                |
| `-f`, `--font`              | `Nunito` | Base font, loaded from Google Fonts                    |
| `-m`, `--mermaid-version`   | `9`      | Major version of mermaid to load                       |
| `-o`, `--output`            |          | Write here instead of in place (one input file only)   |
| `-b`, `--backup`            | off      | Copy each file to `FILE.bak` first; never overwrites an existing backup |
| `-n`, `--dry-run`           | off      | Report what would change, write nothing                |

Mermaid 9 cannot read a diagram's `---` front-matter, so with `-m 9` the front-matter's `config` is rewritten as the equivalent `%%{init: ...}%%` directive. With `-m 10` or later it is left as written. Options such as `layout: elk` and `look: handDrawn` need mermaid 11.

## Development

```bash
direnv allow .          # puts bin/ and exe/ on PATH
bundle install
bundle exec rake        # specs, with a 95% coverage floor
bundle exec rubocop
bundle exec rspec spec/github/wiki/pub/html_cleaner_spec.rb   # one spec file
bundle exec rake doc    # YARD documentation
bundle exec rake gem    # build and install the gem locally
```

Every spec run rewrites `docs/badges/coverage_badge.svg`.

The CLI specs run through Aruba in-process, so the CLI counts towards coverage. They never call the real converter: `spec/fixtures/bin/gwtc` stands in for it through `GWTC`.

The cleaning itself lives in `Github::Wiki::Pub::HtmlCleaner`; the `clean-html` command only parses flags and handles files.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
