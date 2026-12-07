# Interpretation

## Absolute values and anomalies

The control run uses absolute values and the viridis scale. A scenario that is an anomaly has `scnr_anomaly` set to true in the result. Its plot shows the change against the control, on a scale centred at zero.

| Colour | Anomaly |
|:-------|:--------|
| Red | Warmer or more |
| Blue | Colder or less |
| White | No change |

A scenario that is not an anomaly, such as an orbital run, uses absolute values. A result without `scnr_anomaly`, and a bare record vector, also count as absolute.

Panel titles say which: `scenario anomaly - Surface temperature`.

## Colour scales

| Plot | Scale |
|:-----|:------|
| `plot_map`, `plot_hovmoller` | Set per panel by its own data. Control and scenario differ.|
| `plot_difference` | Symmetric about zero, set by the largest difference |
| Animations | Fixed across all frames. One colour means one value. |
| Anomaly animations | Symmetric about zero at the 99th percentile of absolute values. Cells above that saturate. |

!!! warning "Comparing panels"
    Compare panels by their colour bar, not by colour alone.

## Means and weights

A global mean weights each cell by `cos(latitude)`, because cells near the poles cover less area. A plain average gives each row the same weight. It reads 8.5 to 10.6 K too cold for the control surface temperature. All plots and `series` use the weighted mean. Masks keep the weights inside the region.

## What a 96x48 grid can show

| Feature | Expected |
|:--------|:---------|
| Cell size | 3.75 by 3.75 degrees. Features smaller than a few cells are not resolved, such as lakes or mountain ranges. |
| Coastlines | Land is where topography is above 0 m. Coastlines follow cell edges. Small islands and straits are missing or too wide. |
| Poles | The first and last rows are bands near the poles. Zonal means there average over short circles |
| Smoothness | Maps are drawn cell by cell, not smoothed. Sharp edges in a map are cell edges |

## Where a signal comes from

| Question | Plot to use |
|:---------|:------------|
| Where did it change? | `plot_map` of the scenario anomaly, or `plot_difference` of two runs |
| How much, at which latitude? | `plot_zonal` |
| When in the year? | `plot_seasonal`, or `plot_hovmoller` for latitude and season together |
| How fast, and has it settled? | `plot_timeseries` with `annual = true`: a flat line at the end means the run has reached a new balance, a rising line that it has not |
| Which process matters? | Run the model with the process switched off and use `plot_compare` or `plot_members` (see `examples/feedback_deconstruction.jl`) |

## Limitations

- The control run drifts little by design: the model is flux-corrected against the climatology during the spin-up. A flat control line is expected, not an error.
- A short scenario shows the fast response. After 15 years the warming is still rising. See the annual time series. `plot_timeseries` shows how much warming is left.
- Each ensemble member with different physics needs its own spin-up before its output is meaningful.

!!! warning "A plot is not a test"
    A plausible-looking map can still be wrong. Use the run checks of the package (`RangeCheck`) first.
