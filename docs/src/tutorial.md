# Tutorial

This page explains the four steps of a run:

1. Load the input data.
2. Configure an experiment.
3. Run the model.
4. Inspect the result.

The [Examples](examples.md) page shows the same steps as scripts you can run. It also includes an ensemble that finds which processes carry the warming.

## 1. Load input data

```julia
using GREBClimate

jld2_dir = greb_data_dir()                             # see below
fields = load_climatology(jld2_dir; dataset = :ncep)   # or :era
```

[`greb_data_dir`](@ref) returns the dataset directory. It checks these sources in order:

1. An explicit path.
2. The `$GREB_DATA` variable.
3. The `greb_input_data/` folder in the package's top folder.
4. An earlier download.

It downloads the dataset only when none of these exists. The download is 321 MB. The downloaded copy is cached, so it is never fetched again.

You can pass the path yourself. For example: `greb_data_dir("/path/to/greb_input_data")`. You can also give the path directly to `load_climatology`. See [Input data](@ref).

`fields` is a [`ClimateFields`](@ref). It holds the climatology, the grid geometry, the flux corrections, the regional CO₂ mask, and the solar table.

Every physics function takes `fields` as an argument. Nothing is kept in module-global state. One session can therefore hold several independent `fields` values, for example for parameter sweeps.

!!! warning "`load_climatology` returns the data and sets no globals"
    Pass the returned `fields` to [`greb_model!`](@ref) in step 3. A bare [`ClimateFields`](@ref) holds only zeros. A model stepped on zeros finishes without an error. It returns NaN in every field. For this reason, `greb_model!` refuses unloaded fields. See [Data-free runs](@ref) below.

## 2. Configure the experiment

[`preset`](@ref) returns the [`Config`](@ref) of a named experiment. [`preset_names`](@ref) lists the names:

```julia
cfg = preset(:full_model)   # or :co2_double, :elnino, :ssp585, ...
```

A `Config` is immutable. To change a preset's physics, pass a NamedTuple of [`Processes`](@ref) or [`Hydrology`](@ref) options, or build a config from its parts. The [Configuration](@ref) page lists every option.

```julia
cfg = preset(:co2_double; hydrology = (rain = :rh,))
cfg = preset(:custom_co2; path = "my_co2.txt")                     # "year CO2" per line
cfg = preset(:decon_mean_climate; processes = (ocean = :none,))
cfg = preset(:decon_2xco2; processes = (clouds = :uniform,))
cfg = preset(:obliquity; index = 3)
cfg = preset(:earth_sun_distance; percent = 1.5)
cfg = Config(scenario = Scenario(co2 = ConstantCO2(500)))
```

## 3. Run the model

[`greb_model!`](@ref) takes a [`RunSpec`](@ref) (how many years of control and scenario to run) and the config:

```julia
run = RunSpec(ctrl = 5, scnr = 15)
result = greb_model!(run, cfg; jld2_dir = jld2_dir, fields = fields)
```

A run has up to three phases. They run in this order:

1. A flux-correction spin-up. It holds the control climate at the observed climatology.
2. A control run.
3. A scenario run, under the experiment's forcing.

The spin-up and the control run use the control CO₂. That is 340 ppm. Presets that read a CO₂ table use 280 ppm instead. These presets are `:rcp*`, `:ssp*`, `:historical_co2`, `:a1b`, and `:custom_co2`. The scenario sets its own CO₂.

The run reports its progress through the logger. It writes one line per phase and one line per simulated year:

```
[ Info: Flux-correction spin-up: CO2 = 340.0 ppm, 3 yr
[ Info: spin-up year 1: Ts global mean 13.82 °C; 178 E 9 N 26.79; 58 E 51 N 4.85
[ Info: Control run: CO2 = 340.0 ppm, 5 yr
[ Info: 1970: Ts global mean 13.82 °C; 178 E 9 N 26.79; 58 E 51 N 4.85
```

Each yearly line gives the area-weighted annual mean of the surface temperature and its value in two cells. To silence these lines, run under a null logger:

```julia
using Logging
result = with_logger(NullLogger()) do
    greb_model!(run, cfg; jld2_dir = jld2_dir, fields = fields)
end
```

The spin-up is part of the config. The default is `corrections = SpinUp(3)`, the original GREB spin-up.

`Stored()` uses the dataset's corrections and skips the spin-up. Those corrections were computed with the MSCM physics. With the default hydrology, the control therefore drifts. In a `:full_model` run, it drifts by about +2 K over 5 years. The drift also shows up in the scenario anomaly.

`NoCorrections()` runs without any corrections. With the default hydrology, such a run diverges within about 15 years.

## 4. Inspect results

```julia
result.ctrl           # Vector{MonthlyRecord}, one per control-run month
result.scnr           # Vector{MonthlyRecord}, one per scenario-run month
result.ctrl_time[1]   # (year = 1970, month = 1): the time of result.ctrl[1]
result.scnr_time[1]   # (year = 1950, month = 1) for a scenario starting in 1950
result.scnr_anomaly   # true: result.scnr is the change against the control; false: absolute values
```

Each [`MonthlyRecord`](@ref) is a `NamedTuple`. It has these fields: `Ts`, `Ta`, `To`, `q`, `albedo`, `ice`, `precip`, `evap`, `qcrcl`, `sw`, `lw`, `qlat`, `qsens`, `olr`, and `lwdown`. Each field is a `(96, 48)` matrix of that month's mean.

- `olr` is the longwave radiation that leaves to space.
- `lwdown` is the longwave radiation that reaches the surface from the air.

`result.ctrl` holds absolute values.

`result.scnr` holds an anomaly. Each month is the scenario minus the same calendar month of the control's final year.

The scenario stays absolute in two cases. The first is the orbital experiments: `:obliquity`, `:eccentricity`, and `:earth_sun_distance`. Their scenario `output` is `:absolute`. The second is a run with `ctrl = 0`.

!!! warning "Do not use a plain `mean`"
    A plain mean gives the polar rows too much weight. For surface temperature, it reads 8 to 11 K too cold.

[`global_mean`](@ref) weights each row by the cosine of its latitude:

```julia
Ts_global_mean = [global_mean(rec.Ts) for rec in result.ctrl]
```

The year and month of record `i` are `result.ctrl_time[i]` and
`result.scnr_time[i]`:

```julia
july = [rec.Ts for (rec, time) in zip(result.scnr, result.scnr_time) if time.month == 7]
```

The model uses its own calendar. It has 365 days, 730 steps per year, and no leap years. These functions convert between the step and the calendar:

- [`step_of_year`](@ref)
- [`day_of_year`](@ref)
- [`month_of_step`](@ref)
- [`decimal_year`](@ref)

The [Plots and notebook](@ref) page shows how to plot a result.

## 5. Run many configurations

[`run_ensemble`](@ref) runs a list of configs side by side. It returns one entry for each config, in the same order. Each member gives exactly the result it would give when run alone.

The function that you pass first runs on each result inside its task. Only the value that this function returns is kept.

```julia
configs = [preset(:co2_double; hydrology = (evaporation = e,))
           for e in (:original, :skin, :skin_gust)]
warming = run_ensemble(RunSpec(ctrl = 1, scnr = 30), configs;
                       fields = fields, jld2_dir = jld2_dir) do result
    sum(global_mean(rec.Ts) for rec in result.scnr[end-11:end]) / 12
end
```

Start Julia with several threads, for example `julia -t 8,0`. The members then run in parallel.

`ntasks` sets how many members run at once. The default is the number of threads.

Each task uses its own copy of `fields`. Each copy takes about 370 MB.

A member whose physics differs from the default needs its own spin-up. The default is `SpinUp(3)`. The stored corrections fit only one configuration.

## 6. Check a run

[`greb_model!`](@ref) takes an `observer`. This is a function. The model calls it twice per step, with the current state.

Two observers are included. `GREBClimate.RangeCheck()` is one of them. A run can leave the physical range without becoming NaN or Inf. Such a run can look like a valid result. `RangeCheck()` catches this case:

```julia
check = GREBClimate.RangeCheck()
result = greb_model!(run, cfg; jld2_dir = jld2_dir, fields = fields, observer = check)
GREBClimate.in_range(check)   # false if Ts, Ta, To or q left its range
check.first                   # the first step outside, or nothing
check.seen                    # lowest and highest value of each field
```

`GREBClimate.BudgetCheck()` checks the model's bookkeeping. Each store must change by the sum of its flows. Both checks have docstrings in the [API Reference](@ref). [Diagnostics](dev/diagnostics.md) shows a budget report.

## Extreme inputs can diverge

!!! warning "A run can fail without an error"
    Some valid inputs make the model heat without limit. `Ts` then becomes NaN. The run does not stop and does not warn. For unusual inputs, check the run yourself with `RangeCheck` (section 6).

The model does not restrict its inputs. You can push it to extremes.

These are the known fragile regions. They come from a sweep of the inputs, with the default physics and `SpinUp(3)`, over 50 scenario years.

| Input | Safe (tested) | Out of range, but finite | NaN |
|:------|:--------------|:-------------------------|:----|
| `SolarTable(:eccentricity, row)` | Rows 15 to 45 | Rows 6 to 14 and 46 to 53 | Rows 0 to 5 and 54 to 60 |
| `SolarTable(:obliquity, row)` | Rows 0 to 155 | Rows 160 to 230. `Ts` reaches 379 K. | None found |
| `EarthSunDistance(percent)` | -3 % and above, up to +1000 % | -5 %. At -7 %, `Ts` reaches 363 K. | -7.5 % and below |
| `SolarConstant(offset)` | -600 to +100 W/m² | +225 W/m² | +250 W/m² and above |
| CO₂ | Up to 3400 ppm | 5000 ppm and above | 50000 ppm |

A scenario with the default `Processes()`, the default `SpinUp`, and a preset is safe. The following cases are not safe:

- **Combined warm extremes.** CO₂ above about 2000 ppm with a hot orbit can leave the range or give NaN. An extremely warm scenario of any kind can do the same. Each input can be safe alone.
- **Processes switched off.** Several switches together diverge more often. `humidity = :uniform` with the default hydrology under `SpinUp(3)` gives NaN. `vapor_diffusion = false` with `mscm_hydrology()` gives temperatures from 52 K to 450 K.
- **`Stored` and `NoCorrections`.** Both diverge with the default hydrology. Step 3 describes this.

To check a run, pass `GREBClimate.RangeCheck()` as the `observer` (section 6). Then test `GREBClimate.in_range(check)` and `check.first`.

The default limits are:

- `Ts` and `Ta`: 100 to 360 K.
- `To`: 250 to 330 K.
- `q`: 0 to 0.08 kg/kg.

These limits suit the default model. They lie well outside every preset.

The limits can flag a run that is still finite:

- A run with `atmosphere = false` leaves the `Ta` limit. Its `Ta` is not a physical air temperature.
- A hot orbit row can leave the `Ts` or `q` limit and still give finite numbers.

Read `check.seen` and `check.first` before you treat a flag as a failure. You can also pass wider limits.

At the cold end there is a numerical limit, not a divergence. The saturation specific humidity has a floor of 1e-30 kg/kg. The floor matters only at extreme cold, far below any preset or tested run. In the time step, temperatures are floored at `min_T_K` (40 K).

## Data-free runs

Some runs need no dataset. Examples are tests of the configuration, and tests of the CO₂-scenario code paths. Another example is the package's own precompilation, which must not need a 321 MB download. These runs must opt in:

```julia
greb_model!(RunSpec(scnr = 0), cfg; jld2_dir = "", allow_uninitialized = true)
```

!!! warning "No physical meaning"
    The results have only the right shape. Use them to check shapes and code paths. Never use them to read climate numbers.

## Next steps

- The [API Reference](@ref) lists every exported function and type.
- The [Configuration](@ref) page documents every option and preset.
- The [Model overview](@ref) explains what each component computes.
- [Plots and notebook](@ref) shows how to plot a result and explore it interactively.
- The `test/` directory has one file per subject. It shows how the kernels behave under different configurations.
