# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

SolarShadingRayTracing.jl is a Julia package (v0.1.0, requires Julia >= 1.10) for solar shading ray tracing calculations. It is currently in early development — the main module scaffold and CI/CD infrastructure are in place, but domain logic is not yet implemented.

## Commands

### Testing

```julia-repl
julia> # press ]
pkg> activate .
pkg> test
```

To run tests filtered by tag (unit/fast/integration/slow/validation), use `TestItemRunner` directly:

```julia-repl
julia> using TestItemRunner
julia> @run_package_tests filter=ti -> :unit in ti.tags
```

Tests are defined with `@testitem` blocks in `test/test-*.jl` files and discovered automatically via `@run_package_tests` in `test/runtests.jl`.

### Linting and Formatting

Julia code is formatted with JuliaFormatter. All linting runs through pre-commit:

```bash
pre-commit run -a
```

Install pre-commit hooks once after cloning:

```bash
pre-commit install
```

JuliaFormatter must be installed globally:

```julia-repl
pkg> activate
pkg> add JuliaFormatter
```

### Documentation

```bash
julia --project=docs
```

```julia-repl
pkg> dev .   # first time only
julia> using LiveServer; servedocs()
```

### Link Checking

```bash
lychee --no-progress --config lychee.toml .
```

## Architecture

The package uses a Julia workspace (`Project.toml` `[workspace]`) with three sub-projects: the main package, `test/`, and `docs/`.

- **`src/SolarShadingRayTracing.jl`** — the single module file; all public API is exported from here.
- **`test/`** — tests use `TestItems.jl` (`@testitem`, `@testsnippet`, `@testmodule`) instead of plain `@testset`. Each test file is named `test-<topic>.jl`. Tests are tagged with `:unit`, `:fast`, `:integration`, `:slow`, `:validation`.
- **`docs/`** — Documenter.jl site built from `docs/src/*.md`. Pages are auto-discovered by filename order.

## Git Workflow

- Branch naming: `<issue-number>-<imperative-description>` (e.g., `42-add-ray-casting`)
- Keep a linear history; rebase branches on `upstream/main` before opening a PR.
- Commit messages: imperative/present tense with an informative title.

## Release Process

1. Create branch `release-x.y.z`, bump `version` in `Project.toml`, update `CHANGELOG.md`.
2. Merge PR, then comment `@JuliaRegistrator register` on the merge commit to trigger registry submission.
3. TagBot creates the GitHub release automatically after registry merge.
