# dbt Fusion Setup

This document explains how dbt is set up on this system.

## What's Installed

dbt runs on the **dbt Fusion engine** (Rust CLI with built-in `dbt lsp`), not
the older Python `dbt-core`. Since Fusion isn't in nixpkgs yet,
`modules/home/dbt.nix` repackages the official upstream release tarball with
its version, URL, and verified SRI SHA-256 hash pinned in
`packages/sources.json`:

```nix
# modules/home/dbt.nix
dbt      # dbt Fusion CLI (includes built-in `dbt lsp`)
```

This keeps `dbt` fully Nix-managed — reproducible, and not a curl-installed
binary shadowing itself on `$PATH`.

**Updating:** run `./bump-versions.sh && rebuild`. The script checks
`https://public.cdn.getdbt.com/fs/versions.json` (`.latest.tag`), verifies the
downloaded tarball against dbt's `.sha256` sidecar, and updates
`packages/sources.json`.

## Helper Commands

Two scaffolding helpers live in `modules/home/dbt.nix` alongside `dbt`:

```bash
dbt-new <project-name>   # scaffold a new project in ~/Documents/dbt/<name>
dbt-clone-sample          # clone the Jaffle Shop sample project
```

`dbt-new` creates a minimal `dbt_project.yml` and registers a local DuckDB
profile in `~/.dbt/profiles.yml` (without clobbering existing entries), then
initializes git. No per-project Python venv is needed — Fusion is a single
global binary.

```bash
dbt-new my_analytics
cd ~/Documents/dbt/my_analytics
dbt build
```

```bash
dbt-clone-sample
cd ~/Documents/dbt/jaffle_shop
dbt build
dbt compile --write-catalog   # generates catalog.json; docs generate/serve are deprecated in Fusion
```

## VS Code

VS Code (`vscode` package) is installed for the
[dbt VS Code extension](https://docs.getdbt.com/docs/install-dbt-extension),
which unlocks Fusion's interactive features (autocomplete, inline errors,
lineage) directly in the editor.
