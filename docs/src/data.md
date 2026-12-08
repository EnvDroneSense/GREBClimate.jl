# Input data

The model reads a [JLD2](https://github.com/JuliaIO/JLD2.jl) dataset. The dataset holds the climatology, flux corrections, solar forcing, and scenario tables. All of them sit under one directory.

Each field file stores an `Array{Float32}` under `"data"`. It also stores these entries:

- `"dim_names"`
- `"description"`
- `"units"`
- `"source"`
- `"period"`
- `"dataset_version"`

Each file can also store these optional entries:

- `"coords"`: longitude and latitude in degrees, and time in days from 1 January.
- `"ctl"`: the original GrADS metadata.

[`read_field`](@ref) returns the extra entries as `info`. The model computes in `Float32`, so it does not convert data on load.

## Getting the data

At ~439 MB unpacked (a 321 MB download) the dataset is not committed to the repository. [`greb_data_dir`](@ref) fetches and caches it on first use via [DataDeps.jl](https://github.com/oxinabox/DataDeps.jl):

```julia
using GREBClimate
dir    = greb_data_dir()        # asks, downloads (321 MB) and caches on first use
fields = load_climatology(dir; dataset = :ncep)   # or :era
```

GREBClimate looks for the dataset in this order. Only the last step touches the network.

1. An explicit path: `greb_data_dir("/path/to/greb_input_data")`
2. `ENV["GREB_DATA"]`
3. `greb_input_data/` folder in the package's top folder
4. `GREB-input-data-v2` DataDep (if it was downloaded before)
5. DataDep; downloaded after you confirm + verified with SHA256.

| | Source |
|--:|:-------|
| 1 | an explicit path, `greb_data_dir("/path/to/greb_input_data")` |
| 2 | `ENV["GREB_DATA"]` |
| 3 | `greb_input_data/` in the package's top folder |
| 4 | the `GREB-input-data-v2` DataDep, if it was downloaded before |
| 5 | the same DataDep, downloaded (after asking) and SHA256-verified |

The download is cached under `~/.julia/scratchspaces/.../datadeps/GREB-input-data-v2`. It downloads once per machine. A dataset from GREBClimate 2.2.x (`GREB-input-data`) is neither used nor deleted.

### Packs

The dataset comes in five packs. The first download asks whether to fetch the whole dataset (321 MB):

- **Yes**: fetches all five packs (does not ask again)
- **No**: fetches the `core` pack only. This is enough for a default run. 

Use `packs = :core` to skip the question.

If a run needs an optional pack, it stops with an error that names the pack. Call [`download_greb_pack`](@ref) to add it. The tool never adds packs to a cached dataset or to a folder you supply.

| Pack | Files | Download | Needed for |
|:-----|------:|---------:|:-----------|
| `core` | 17 | 103 MB | every run |
| `era` | 4 | 38 MB | `load_climatology(dir; dataset = :era)` |
| `cmip5` | 5 | 54 MB | `:rcp85_boundary` experiment |
| `enso` | 10 | 121 MB | `:elnino` & `:lanina` experiments |
| `solar` | 3 | 4 MB | `:paleo_231kyr`, `:paleo_solar_modern_co2`, `:eccentricity` and `:obliquity` experiments |

Two environment variables control downloads:

| Variable | Effect |
|:---------|:-------|
| `DATADEPS_ALWAYS_ACCEPT=true` | Skip the download prompts and fetch everything |
| `DATADEPS_DISABLE_DOWNLOAD=true` | Makes a download throw an error instead |

!!! warning "CI and non-interactive sessions"
    Set `DATADEPS_ALWAYS_ACCEPT=true`. Without it the session blocks while it waits on stdin.

The tests and benchmarks never download data. They resolve the dataset with `allow_download=false`. That stops after step 4 of the resolution order. Data-dependent work is skipped when no local copy exists.

!!! tip "Pluto"
    Pluto has no terminal to answer the download question. Run `using GREBClimate; greb_data_dir()` once in a REPL first. The download is cached for every project.

## Loading

[`load_climatology`](@ref) returns a [`ClimateFields`](@ref). The value holds the climatology, grid geometry, flux corrections, and solar table. It does not set global state. Pass the value to [`greb_model!`](@ref) with `fields = ...`. You can hold several independent instances in one session, for example for parameter sweeps.

A bare `ClimateFields()` holds only zeros. `greb_model!` refuses it. Runs that need no data must opt in. See [Data-free runs](@ref).

## Input checks

A loader refuses an input that would give a wrong result without an error. It raises an `ArgumentError` that names the file. Each loader opens its files through one helper, so the checks are the same everywhere.

| Check | Refused input |
|:------|:--------------|
| Dataset version | A file with a different `dataset_version` |
| Table size | A table of the wrong size, or one containing NaN or Inf. An ocean-only field may hold NaN at land cells |
| CO2 file | A repeated year, or a value that is NaN, Inf, or negative. The error message gives the line |
| Solar table | A table that is not `48 x 730`, or one containing NaN or Inf |
| Data directory | A directory that does not exist |

## Directory structure

```
greb_input_data/                    # 39 files, ~439 MB
├── static/
│   ├── global.topography.jld2      # 2D (96×48)
│   └── greb.glaciers.jld2          # 2D (96×48)
├── climatology/                    # 31 files; all 3D (96×48×730) unless noted
│   │   # dataset=:ncep
│   ├── ncep.tsurf.1948-2007.clim.jld2
│   ├── ncep.zonal_wind.850hpa.clim.jld2
│   ├── ncep.meridional_wind.850hpa.clim.jld2
│   ├── ncep.atmospheric_humidity.clim.jld2
│   ├── ncep.soil_moisture.clim.jld2        # also used by dataset=:era
│   │   # dataset=:era (alternative to the ncep.* four above)
│   ├── erainterim.tsurf.1979-2015.clim.jld2
│   ├── erainterim.zonal_wind.850hpa.clim.jld2
│   ├── erainterim.meridional_wind.850hpa.clim.jld2
│   ├── erainterim.atmospheric_humidity.clim.jld2
│   │   # common to both datasets
│   ├── isccp.cloud_cover.clim.jld2
│   ├── woce.ocean_mixed_layer_depth.clim.jld2
│   ├── Tocean.clim.jld2
│   ├── erainterim.omega.vertmean.clim.jld2
│   ├── erainterim.omega_std.vertmean.clim.jld2
│   ├── erainterim.windspeed.850hpa.clim.jld2
│   ├── flux_corrections.jld2       # Tsurf/vapor/Tocean corrections
│   │   # CMIP5 RCP8.5 anomalies - climate-change experiments only
│   ├── cmip5.{tsurf,zonal.wind,meridional.wind,windspeed,omega}.rcp85.ensmean.forcing.jld2
│   │   # ENSO anomalies - :elnino / :lanina only (10 files)
│   └── erainterim.{tsurf,zonal.wind,meridional.wind,windspeed,omega}.{elnino,lanina}.forcing.jld2
├── solar/
│   └── solar_radiation.clim.jld2   # 2D (48×730)
├── solar_scenarios/                # pack solar
│   ├── solar_paleo.jld2
│   ├── solar_eccentricity.jld2     # (ecc_index, lat, time)
│   └── solar_obliquity.jld2        # (obl_index, lat, time)
└── scenario/                       # core
    ├── ipcc_scenarios.jld2         # "scenarios", "labels", "periods"; keyed "rcp26" ... "rcp85", "ssp119" ... "ssp585", "hist"
    └── historical_emissions_population.jld2   # not read by the model (11 KB)
```

The CO2 tables in `ipcc_scenarios.jld2` have a label. Read it with [`co2_scenario_label`](@ref).

- The `rcp*` tables hold an equivalent concentration. Their label is `:co2_equivalent`.
- The `ssp*` tables and `hist` hold CO2 only. Their label is `:co2`.

The SSP tables use the historical record before 2009.

## Regenerating the data (maintainers)

You do not need this to run the model.

The raw GREB `.bin` inputs come from several upstream sources. They are not redistributed. [`DATA_README.md`](https://github.com/EnvDroneSense/GREBClimate.jl/blob/main/DATA_README.md) documents them.

```bash
julia --project=. tools/dataset/convert_greb_to_jld2.jl <input_dir> [output_dir]   # default: greb_input_data/
julia --project=. tools/dataset/package_dataset.jl greb_input_data dataset_packs
```

The second command does three things:

1. It checks the tree against the tools' file list.
2. It builds the five reproducible `tar.xz` archives. This needs GNU `tar` and `xz`.
3. It prints the `DATA_PACKS` block. Paste that block into `src/data.jl`.

Attach the archives to the `data-v2` release after you paste the block. The full reference is the developer page "Dataset tools".