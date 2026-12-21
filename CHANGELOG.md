## [Unreleased]

## [0.2.0] - 2026-12-20

- `gwp wiki init`, `generate`, `check` and `publish`: generate a GitHub wiki from `docs/wiki.yml`, keep it current in CI, and push it to `<repo>.wiki.git`.
- `Github::Wiki::Pub.renderer(name) { |config, site| ... }` registers a custom page renderer from the file `renderers:` names in `docs/wiki.yml`.
- `gwp setup` installs the gwtc converter, honours `GWTC`, and names the cause when npm is missing, the install fails, or gwtc is still not on `PATH` afterwards. `clean-html` no longer installs it, and the "gwtc not found" hint now points at `gwp setup`.
- Cleaned HTML reads on a phone: below 992px wide, content takes the full width and the table of contents opens from the hamburger button as a dropdown (a small inline script; `--no-styles` turns it off). Re-cleaning replaces any earlier head block, CRLF files and 0.1.0 output included.
- `-v/--verbose` works on every command, `clean-html` and `setup` included.
- Ctrl-C prints `interrupted` and exits 130 without a backtrace.
- CI runs specs and RuboCop on Ruby 4.0; RuboCop's relaxed style comes from the `relaxed-rubocop` gem.
- Breaking changes are listed in the README under "Breaking changes between 0.1.0 → 0.2.0".

## [0.1.0] - 2026-10-29

- Initial release
