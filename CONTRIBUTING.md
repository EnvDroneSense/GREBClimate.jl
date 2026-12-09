# Contributing to GREBClimate.jl

Contributions are welcome - bug reports, physics questions, performance work, documentation fixes. 
This page covers how to get the package running locally, what the test suite expects, and a couple coding conventions.

## Getting set up

```bash
git clone https://github.com/EnvDroneSense/GREBClimate.jl.git
cd GREBClimate.jl
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

## Project structure

```
GREBClimate.jl/
├── src/                        # the package (module GREBClimate)
│   ├── GREBClimate.jl          # module shell + include order
│   ├── core/                   # the model's backbone
│   │   ├── constants.jl        # grid/physical constants
│   │   ├── state.jl            # ClimateFields, ModelState, workspaces
│   │   ├── tendencies.jl       # per-timestep physics pipeline
│   │   ├── budgets.jl          # shared flux sums, BudgetCheck (the observer's budget check)
│   │   ├── output.jl           # diagnostics!/output!/time_loop!
│   │   ├── calendar.jl         # ModelTime, step_of_year, decimal_year
│   │   ├── postprocess.jl      # monthly climatology/anomalies
│   │   ├── model.jl            # init_model!/qflux_correction!/greb_model!
│   │   └── ensemble.jl         # run_ensemble
│   ├── config/                 # Config parts, presets, RunSpec, resolve()
│   ├── forcing/                # forcing(): CO2 and sunlight per timestep
│   ├── physics/                # radiation.jl, hydrology.jl, ocean.jl, circulation.jl
│   ├── data.jl                 # greb_data_dir(): dataset location + DataDep
│   └── io.jl                   # JLD2 loaders
├── ext/                        # GREBEnzymeExt.jl: Enzyme rules, loaded only with Enzyme
├── test/                       # one file per subject; SHARD in support/selection.jl lists them
│   └── data/                   # golden and preset references (see below)
├── benchmark/                  # timing harness (run.jl, README.md)
├── docs/                       # Documenter site
├── examples/                   # user examples: quickstart.jl, feedback_deconstruction.jl
├── viz/                        # plotting toolbox + Pluto notebook (notebooks/), own Project.toml
├── tools/                      # maintainer scripts: dataset/, checks/ (see tools/README.md)
├── DATA_README.md              # raw .bin input inventory (maintainers)
└── CHANGELOG.md
```

Git ignores `greb_input_data/` (the dataset) and `Data/` (raw `.bin` inputs).

## Input data

The package needs the GREB input dataset (439 MB unpacked, a 321 MB download) to run the model. `greb_data_dir()` resolves it in this order:

1. an explicit path you pass
2. the `GREB_DATA` environment variable
3. `greb_input_data/` in the package's top folder
4. a copy downloaded earlier
5. a download via [DataDeps.jl](https://github.com/oxinabox/DataDeps.jl)

Only step 5 touches the network, and it prompts before downloading. See [DATA_README.md](DATA_README.md) for the raw-file inventory.

You do **not** need the dataset to contribute. Tests that require it resolve with `allow_download=false` and skip when it is absent. This is how CI runs.

## Tests

```bash
julia --project=. -e 'using Pkg; Pkg.test()'
```

While developing, run only what a change needs: `julia --project=. test/support/changed.jl --run`. The whole suite is the gate before you open a pull request.

- A new test file needs a row in the `SHARD` table in [test/support/selection.jl](test/support/selection.jl), or it will not run.
- A test that calls `greb_data_dir` must pass `allow_download=false`.
- The workflow `Optional tests` runs `test_enzyme.jl` when `ext/` changes, every week and by hand. The main CI does not run it.
- CI has no dataset, so the golden, MSCM, deconstruction and orbital-table tests skip there. Run the whole suite locally with the dataset.

The developer docs page [Testing](docs/src/dev/testing.md) has every command and the rules for new tests; [test/README.md](test/README.md) maps the files.

## Conventions

- Fields use `Float32`.
- Kernels do not allocate memory.
- Four kernels do not use `@turbo`.

To check that a change does not alter results, run `tools/checks/bit_identity.jl`.

Source folders follow `.JuliaFormatter.toml`. A CI job fails on unformatted files.

See [Code conventions](docs/src/dev/conventions.md) for the details, the formatting command, and the docs build.

## Branches

| Branch | Role |
|---|---|
| `main` | Released code only |
| `dev` | Integration; fixes that are not physics modules collect here |
| `dev-refactor` | Structural (non-physics) refactoring, from `dev` |
| `refactor/<item>` | Optional item branch, from `dev-refactor`; merges back into it |
| `physics/<module>` | One physics module each, from `dev` |
| `archive/*` (tags) | Old branch tips kept for reference |

Open pull requests against the branch you branched from. Shared infrastructure (hooks, loaders, formats) goes on `dev-refactor` and reaches `dev` before a module relies on it; keep infrastructure and module code in separate commits. A `physics/*` branch can be frozen when nothing else depends on it; `physics/volcanic` is frozen, so do not build on it.

## Opening a pull request

- Say what changed and why; if the physics moved, say which numbers moved.
- Keep the test suite green, including the golden regression.
- New behavior needs a test. New exported names need a docstring.
- Note user-visible changes in [CHANGELOG.md](CHANGELOG.md).

## Reporting a bug

Before you open an issue, check two things:

1. The input data is complete, and it is where `greb_data_dir()` expects it.
2. Your Julia and package versions meet the requirements.

Then open an issue. Include these items:

- The Julia version, from `versioninfo()`
- The OS
- The experiment configuration. This is the `preset` or `Config` call, and any options you changed
- The full error, or the unexpected output

Use a short `RunSpec`, so the problem reproduces quickly.

## Roadmap

We especially welcome contributions to these items:

- **NetCDF output** - optional direct write of monthly means.
- **Visualization dashboard** - interactive maps and time series, similar to the [MSCM interactive database](https://mscm.dkrz.de/GREB_model.html?locale=EN).
- **Physics guide** - a derivation-level companion to the [Model overview](https://EnvDroneSense.github.io/GREBClimate.jl/stable/model/).

## Credits

GREBClimate.jl is a Julia translation. The model itself is the work of the GREB developers at Monash University:

- **Dietmar Dommenget** - original GREB model
- **Janine Flöter** - original GREB model
- **Tobias Bayr** - GREB development
- **Christian Stassen** - hydrological cycle (MSCM)
- **Kerry Nice, Mike Rezny, Dietmar Kasang** - Monash Simple Climate Model experiments and database

To cite the model, use [CITATION.cff](CITATION.cff).

The Julia package is the work of:

- **Thomas Struys** (UGent) - Julia translation and optimization
- **Michiel Stock** (UGent) - Julia development guidance, initial package refactor

If you contribute, add yourself here.
