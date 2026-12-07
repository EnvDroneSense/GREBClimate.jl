# Plots

Every plot takes one of two inputs:

- A `greb_model!` result. The plot draws the control and the scenario as separate panels.
- A plain vector of monthly records.

Each plot returns a `Plots.Plot`. Show it, or save it with `savefig`.

## One run

| Function | Shows | Use it to see |
|:---------|:------|:--------------|
| `plot_map` | One variable over the globe. Averaged over the run (`month = :mean`), or the last month (`:last`), or month `n` | *Where* a quantity is high or low. For the scenario, where it changed most |
| `plot_timeseries` | The global mean per month. With `annual = true`, the mean per year. `mask` limits it to a region | *How fast* the climate changes, and whether it has settled |
| `plot_seasonal` | The mean of each calendar month, over all years in the run | The seasonal cycle, and for the scenario which seasons changed most |
| `plot_zonal` | The mean over longitude, plotted against latitude | The latitude profile (e.g. polar amplification) |
| `plot_hovmoller` | The mean over longitude. Colour shows value, with month (x) and latitude (y) | How a signal moves between latitudes and seasons (e.g. polar warming that peaks in one season each year) |
| `evolution` with `evolution_frame` or `evolution_gif` | The map for each month, or each year, on a fixed colour scale | How the map changes through the run. The same colour means the same value in every frame |

```julia
plot_map(result; var = :Ts, fields = fields)
plot_timeseries(result; annual = true)
plot_timeseries(result; annual = true, mask = band_mask(fields.z_topo; south = 66.5))  # Arctic
plot_seasonal(result; var = :precip)
plot_zonal(result)
plot_hovmoller(result)

ev = evolution(result; var = :Ts, step = :year)
evolution_frame(ev, 3; fields = fields)
evolution_gif("run.gif", ev; fields = fields)
```

Figures: a 2xCO2 run of 15 years after a 3-year control. `plot_map` shows the control and the scenario (the change against the control):

![Maps of the control surface temperature and the scenario anomaly](../assets/viz/map.png)

`plot_hovmoller`: the warming at the poles repeats with the seasons, and the tropics warm evenly.

![Hovmoller diagram of the surface temperature](../assets/viz/hovmoller.png)

## Several runs

| Function | Shows | Use it to see |
|:---------|:------|:--------------|
| `plot_difference(a, b)` | `a - b` of two record vectors, as a map. The scale is centred at zero | *Where* one run differs from the other |
| `plot_compare(members)` | The global mean of several runs, as lines on one set of axes | Which run warms faster or settles higher |
| `plot_members(members)` | One bar per ensemble member | The size of each member's effect, with `baseline` as a difference to one member |

!!! warning "Anomaly scenarios"
    Make an anomaly scenario absolute with `to_absolute` before you difference it against its control.

```julia
plot_difference(to_absolute(result.scnr, result.ctrl), result.ctrl; fields = fields)   # where the doubled CO2 acts
plot_difference(a.scnr, b.scnr; fields = fields)                                     # two scenarios of one preset

plot_compare(["full model" => full, "no ice albedo" => no_ice])   # greb_model! results
plot_members(["full model" => 2.76, "no ice albedo" => 2.52]; xlabel = "warming [K]", baseline = "full model")
```

`plot_difference` of the scenario against the control shows where the **doubled CO2** acts:

![Difference map of the scenario and the control](../assets/viz/difference.png)

`plot_members` takes plain numbers, for example the values a `run_ensemble` reducer returns (see `examples/feedback_deconstruction.jl`).

Given a `greb_model!` result, the plots read the year and month of each record from its `ctrl_time` and `scnr_time`, so an animation frame is titled `Jul 1950`. A bare record vector carries no times and is counted from January of year 1.
