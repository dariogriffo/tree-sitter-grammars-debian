# tree-sitter grammars for Debian and Ubuntu

Compiled [tree-sitter](https://tree-sitter.github.io/) grammars, one package
per language, for every Debian and Ubuntu release served by
[deb.griffo.io](https://deb.griffo.io). They are built for Emacs's built-in
tree-sitter modes, and work with no `treesit-install-language-grammar`, no C
compiler and no configuration:

```sh
sudo apt install tree-sitter-grammars        # every grammar below
sudo apt install libtree-sitter-rust         # or just the ones you need
```

Open a Rust file and `M-x rust-ts-mode`, or map the modes in as usual:

```elisp
(setq major-mode-remap-alist '((c-mode . c-ts-mode) (python-mode . python-ts-mode)))
```

## Grammars

bash, c, cpp, cmake, css, dockerfile, elixir, heex, go, gomod, html, java,
javascript, jsdoc, json, lua, php, phpdoc, python, ruby, rust, toml,
typescript, tsx and yaml: the languages Emacs 30 has a `*-ts-mode` for.
`grammars.tsv` lists the upstream repository and tag of each.

## What each package holds

- `/usr/lib/<triplet>/libtree-sitter-<lang>.so`, where Emacs looks after
  `~/.emacs.d/tree-sitter/`, so a grammar you built yourself there still wins.
- `/usr/share/tree-sitter/<lang>/queries/`, the grammar's own queries.
- `/usr/share/nvim/site/parser/<lang>.so`, a link that lets Neovim load the
  parser (highlighting there still needs queries, such as nvim-treesitter's).
  Not for c and lua, whose bundled Neovim parsers it would shadow.

## Why ABI 14

Emacs uses the distribution's libtree-sitter: 0.20 on Ubuntu 24.04 and 0.22
on Debian 13 load grammar ABI 13 and 14 only, and most grammars now ship an
ABI 15 parser, which those reject (`version-mismatch: 15`). Those grammars are
regenerated here at ABI 14 from their `src/grammar.json`, and load on every
release.

## Which versions

Each grammar is the newest upstream tag that passes the Emacs test
(`test/check.el`) on Ubuntu 24.04 (Emacs 29.3), Debian 13 (Emacs 30.1) and
Debian sid (Emacs 30.2). The test loads the grammar, parses a sample, starts
the language's `*-ts-mode`, and runs every font-lock query the mode enables
at the highest level, then fontifies and indents the sample. A grammar
release that renames a node Emacs's mode relies on fails that, and is held
back until a later tag passes. `check-upstream.yml` tries newer tags every
Friday and releases what passed.

## Building

```sh
./build.sh 2026.11.28 1                  # every grammar, every architecture, into out/
./build.sh 2026.11.28 1 amd64 rust,go    # a subset
test/run_tests.sh out                    # the Emacs test (needs Docker)
./find_passing_tag.sh cmake              # the newest tag of one grammar that passes
```

Everything builds on amd64: each parser is generated once and cross-compiled
for amd64, arm64, armhf, armel, i386, ppc64el, s390x, riscv64 and loong64.

## Licenses

Each package's `copyright` is its grammar's own license; the release workflow
checks every one at the tag built. This repository's scripts are MIT.
