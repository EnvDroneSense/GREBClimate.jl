---
name: docs-check
description: Use before saying that docs are correct or updated, after a change to the name, signature or return value of an exported function, after a rename, and when reviewing README.md, DATA_README.md, CONTRIBUTING.md or docs/.
---

# Docs check

Reading a snippet is not checking it: **run it.** A quick-start once ran on an all-zero climatology, reported a -40 degC world and exited 0.

## The checks

| Check | Command |
|---|---|
| Documented snippets give sensible numbers | See below |
| Local Markdown links and Julia version claims (seconds, CI runs it) | `julia .claude/skills/docs-check/check_docs.jl` |
| Cross-references, docstrings of exports, doctests | `julia --project=docs docs/make.jl` |

A clean docs build prints only a "Skipping deployment" notice and a size warning for `api.md`. If `Pkg.develop` says the UUID already exists, delete the gitignored `docs/Manifest.toml`.

## Running the snippets

`README.md`, `docs/src/tutorial.md`, `docs/src/examples.md` and `examples/quickstart.jl` show the same flow and drift independently.

```bash
julia --project=. -t 2,0 examples/quickstart.jl       # needs the dataset
julia --project=. examples/quickstart.jl --data-free  # numbers mean nothing
```

For a snippet the example does not cover, run it verbatim from a scratch file.

Check the numbers, not the exit code. For a `:full_model` control run with the default `SpinUp(3)`:

| Value | Healthy |
|---|---|
| Logged line (area-weighted annual mean) | `1970: Ts global mean 13.82 degC` |
| `mean(result.ctrl[1].Ts)` (unweighted, one month) | 276.94 K |

`NaN` means a zero climatology. A logged value above 14 degC means the spin-up did not run.

## Reporting

Say which checks ran and what they printed. If a check fails, fix the docs, unless the code is wrong.
