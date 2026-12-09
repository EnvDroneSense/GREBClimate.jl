# Troubleshooting

Some error messages start with a code in brackets, for example `[D1] dataset directory not found: ...`. Find the code on this page for the cause and the fix. The codes are `D` for data and `R` for a run. A message without a code explains itself.

## D1 - Dataset directory or file not found

**Message starts with:** `[D1] dataset directory not found`, `[D1] GREB_DATA points at a directory that does not exist`, `[D1] dataset file not found`.

**Cause:** the path does not exist, or the dataset is not downloaded.

**Fix:** use one of these.

- Call [`greb_data_dir`](@ref) without an argument. It downloads the core dataset the first time.
- Set `ENV["GREB_DATA"]` to the folder of the dataset.
- Pass the folder yourself: `greb_data_dir("/path/to/greb_input_data")`.

A `greb_input_data` folder next to the package is used before any download. See [Input data](@ref).

## D2 - Dataset file has the wrong version or is incomplete

**Message starts with:** `[D2] ... is dataset version 1, GREBClimate reads 2`, `[D2] ... missing in ...: the file is incomplete`.

**Cause:** the files come from another release of the dataset, or a download stopped half way.

**Fix:** delete the dataset folder that the message names, then call [`greb_data_dir`](@ref) again. A local `greb_input_data` folder must be rebuilt, because it is used before the download.

## D3 - Optional dataset pack missing or incomplete

**Message starts with:** `[D3] dataset file not found: ... Add pack :era with download_greb_pack(:era)`, `[D3] pack :cmip5 is incomplete`.

**Cause:** the run needs a file from an optional pack (`:era`, `:cmip5`, `:enso`, `:solar`) that is not in the dataset folder.

**Fix:** call `download_greb_pack(:era)`, with the pack name from the message. See [`download_greb_pack`](@ref). If the pack is incomplete, delete the folder that the message names first.

## R1 - Uninitialized fields

**Message starts with:** `[R1] greb_model! got uninitialized ClimateFields`.

**Cause:** `greb_model!` got a `ClimateFields()` that holds only zeros. A model run on zeros ends without an error and returns NaN.

**Fix:** load the data and pass it on.

```julia
fields = load_climatology(jld2_dir; dataset = :ncep)
greb_model!(run, config; jld2_dir, fields)
```

For a run without data (precompilation, tests of the configuration), pass `allow_uninitialized = true`. The output is then NaN, and the checks of R2 and R4 are off.

## R2 - Run diverged

**Message starts with:** `[R2] run diverged in 1973: global mean Ts is NaN`.

**Cause:** the temperature or humidity grew without limit. Two causes are common:

- The flux corrections do not match the configuration. The default hydrology needs corrections from a spin-up of the same configuration.
- A deconstruction switch is off with the default hydrology, for example `vapor_diffusion = false` or `humidity = :uniform`. See [Configuration](@ref).

**Fix:** use [`SpinUp`](@ref) corrections for the configuration you run, or use [`mscm_hydrology`](@ref) with the deconstruction switches.

## R3 - CO2 table has no value for a year

**Message starts with:** `[R3] CO2 table: no value for year 2101, it holds 1850-2100`.

**Cause:** the scenario runs from `start_year` for `scnr` years. The CO2 table does not cover one of these years.

**Fix:** shorten `scnr`, change `start_year` in the [`Scenario`](@ref), or use a table that covers the years. A [`CO2File`](@ref) takes one `year ppm` line per year.

## R4 - Fields do not fit the model

**Message starts with:** `[R4] z_topo looks like ocean depth, not height`, `[R4] mixed-layer depth: got 0.0 m at ocean cell ...`.

**Cause:** the topography holds ocean depth instead of a height with ocean cells at 0 m or just below, or the mixed-layer depth is 0 or less at an ocean cell. The data files are wrong or from another source.

**Fix:** load the fields with [`load_climatology`](@ref) from the dataset. If you use your own fields, correct the sign of `z_topo` or the depth. `allow_uninitialized = true` skips the check, but the result is not valid.
