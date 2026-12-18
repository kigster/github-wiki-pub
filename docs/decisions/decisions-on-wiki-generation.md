# Decisions on wiki generation

Settled 2026-11-07, in a conversation that began by rewriting OpenLanes' `bin/wiki-gen` and ended by moving it here.

## What we are building

`gwp wiki` grows four commands next to `to-html`:

| Command | What it does |
| --- | --- |
| `gwp wiki init` | Reads the repository and writes a draft `docs/wiki.yml`, then stops. A human edits it. |
| `gwp wiki generate` | Builds the wiki pages from `docs/wiki.yml` into `wiki/` (or `--out DIR`). |
| `gwp wiki check` | Builds into a temporary directory and diffs it against `wiki/`; exits 1 when stale. |
| `gwp wiki publish` | Builds with wiki-style links, clones `<repo>.wiki.git`, syncs, commits and pushes. `-n` stops before the push. |

## Decisions

- **W1: the YAML is the single source of IA truth.** Title, front page, sidebar, footer, page names, nesting, groupings and every page's sources live in one file, `docs/wiki.yml` by default. The gem holds no page list of its own. A project keeps the YAML and, at most, a small renderers file.
- **W2: pages are derived, never hand-written.** Every page is lifted from a named markdown section, read from a file the repository generates, or scanned from code. Each page lists its sources at its foot. Every emitted file carries a generator marker, and marked files are deleted before a run, so a page removed from the YAML disappears from the wiki.
- **W3: page types are generic.** `from` (lift sections), `collection` (one page per file), `frontmatter_table` (a table of frontmatter keys over a glob), `diagrams` (Mermaid files, grouped by their H1, with an optional source doc comment and a frozen "before" comparison), `justfile`, `ci` (CircleCI or GitHub Actions). Anything else goes through `renderers:`, a Ruby file that registers `Github::Wiki::Pub.renderer(:name) { |cfg, site| ... }`.
- **W4: running a command is opt-in.** A `from:` entry may lift from a command's output (`command: bundle exec openlanes docs`) only when `project.allow_commands: true`. A wiki config is not supposed to be a way to run code by default.
- **W5: deterministic output.** A page is stamped with the date of the newest commit to its own sources, the footer with the newest commit to any source; never today's date. The output directory is never a source, so committing the pages does not change them. `check` masks the stamps (dates, gem version) before comparing, so it gives the same answer on any day, after a gem upgrade, and when sources and pages share a commit. A git failure stops the build instead of falling back to today. mdformat runs only when its GFM plugin is present: a bare mdformat escapes every `|` and destroys tables.
- **W6: links are rewritten relative to their source file.** `../REVIEWING.md` written in `docs/decisions/` means `docs/REVIEWING.md`. A link to a file that is a whole wiki page becomes a wiki link; an image becomes a raw URL; anything else becomes a blob URL at `--ref`. Links inside code spans and fences are left alone. A link to a missing file is reported.
- **W7: drift is reported, not fixed.** A page with `drift: true` lists missing sections, broken links, diagram files no group lists, groups naming a diagram that does not exist, and files matching `drift.uncovered` that no page uses. The output directory is never a source: no glob sees it, so the wiki never reports its own pages and a second `generate` changes nothing.
- **W8: `init` drafts, a human decides.** It finds markdown clusters at any depth, rolls single-file leaves into their parent, and ranks clusters by count. A cluster that is deep, or whose subtree shape repeats under many siblings (recordings, fixtures), is written commented out with the reason it was skipped. It classifies by content: shared frontmatter becomes `frontmatter_table`, mostly-Mermaid becomes `diagrams`, prose becomes `collection`. It refuses to overwrite an existing file without `--overwrite`.
- **W9: project identity comes from top-level manifests only.** `name` from the first of `*.gemspec`, `Cargo.toml`, `package.json`, `pyproject.toml`, `go.mod`, `mix.exs`, `config/application.rb`, the git remote, the directory. `title` from the README's H1, else the titleized name. `tagline` from the manifest summary or description, else the README's first paragraph. `repo` from the manifest homepage when it is a GitHub URL, else `origin`. Nested manifests (`web/package.json`) are workspace members and never count. Each guessed value carries a comment naming its source.
- **W10: publishing.** The wiki repository does not exist until one page is created in the web UI; `publish` says so, with the steps, instead of failing mute. It clones over SSH, retries over HTTPS with the `gh` credential helper, removes only marked pages so hand-written wiki pages survive, and commits as `gwp`. `--remote URL` overrides the clone URL.

## Not in scope

- Semantic grouping. The machine finds what exists; a person decides what it means (the five architecture areas of OpenLanes cannot be guessed from paths).
- Moving OpenLanes onto the gem. That follows in OpenLanes, in a worktree, once this ships.
