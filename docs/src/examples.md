# Examples

Two scripts in `examples/` show the steps of the [Tutorial](tutorial.md) in full. Run each script from the repository root. Each script reads the dataset the way [`greb_data_dir`](@ref) does. Each script takes an optional dataset directory as its last argument.

| Script | Question it answers | Command |
|:-------|:--------------------|:--------|
| `examples/quickstart.jl` | What does one run look like? What does a switched-off process change? | `julia --project=. -t 2,0 examples/quickstart.jl` |
| `examples/feedback_deconstruction.jl` | Which processes cause the warming from doubled CO2? | `julia --project=. -t 4,0 examples/feedback_deconstruction.jl` |

## Quick start

The script runs `preset(:co2_double)` for 2 control years and 10 scenario years. It then runs the preset again with the ice-albedo feedback switched off.

It prints two results:
- The global-mean control temperature.
- The warming of each scenario year. The warming is an anomaly against the last control year.

```text
control: global-mean Ts 287.0 K

year   warming [K]   without ice albedo [K]
   1          0.62              0.51
   2          1.03              0.88
   3          1.21              1.06
   ...
  10          1.95              1.77
```

The code has five steps. Each step matches one section of the tutorial.

| Step | Code |
|:-----|:-----|
| 1. Input data | `dir = greb_data_dir(...)`, then `fields = load_climatology(dir; dataset=:ncep)` |
| 2. Experiment | `cfg = preset(:co2_double)` |
| 3. Run | `greb_model!(RunSpec(ctrl=2, scnr=10), cfg; jld2_dir=dir, fields=fields)` |
| 4. Result | `result.ctrl` and `result.scnr` hold one record per month. |
| 5. A change | `preset(:co2_double; processes=(ice_albedo=false,))` runs the same experiment with one process off. |

Pass `fields` to every run in a session. The climatology then loads once.

The `--data-free` option runs the script on empty fields (needs no dataset). It checks that the calls work. Its numbers have no meaning.

## Feedback deconstruction

The script runs doubled CO2 twice. The first run uses the full model. The second run switches off each process in turn. It uses [`run_ensemble`](@ref) (experimental, see [Ensembles](ensemble.md)) to run the members side by side.

The script prints the warming of the last scenario year for each member. It writes the table to `examples/out/feedback_deconstruction.csv` (git-ignored).

```text
member                     warming [K]  vs full [K]
full model                        2.76          0.0
no ice albedo                     2.52        -0.24
uniform clouds                    2.58        -0.18
no moisture convergence           2.53        -0.23
no deep ocean                     2.99         0.23
no transport                      2.85         0.09
no water cycle                    1.58        -1.18
```

It takes about a minute with 4 threads. Members with different physics get their own spin-up. The differences do not add up to the full warming, because the processes interact. 

!!! warning "Memory"
    Each member holds about 370 MB of fields. Check the free memory before you raise the thread count.

## Further reading

| Page | Holds |
|:-----|:------|
| [Tutorial](tutorial.md) | The steps of a run, configuration switches, experiment keywords, results, a short ensemble |
| [Ensembles](ensemble.md) | `run_ensemble` (experimental): keywords, memory, cautions |
| [Configuration](configuration.md) | Every `Config` part and its options |
| [Plots and notebook](viz/index.md) | The `viz/` toolbox that draws a result |
