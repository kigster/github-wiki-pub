## [Unreleased]

## [0.2.0] - 2026-12-20

- `gwp wiki init`, `generate`, `check` and `publish`: generate a GitHub wiki from `docs/wiki.yml`, keep it current in CI, and push it to `<repo>.wiki.git`.
- `gwp setup` installs the gwtc converter, honours `GWTC`, and explains every failure; `clean-html` no longer installs it.
- Ctrl-C exits 130 without a backtrace.
- CI runs specs and RuboCop on Ruby 4.0; RuboCop's relaxed style comes from the `relaxed-rubocop` gem.
- Breaking changes: see the README's "Latest Release: Backwards Compatibility".

## [0.1.0] - 2026-10-29

- Initial release
