```@meta
CurrentModule = GREBClimate
```

# Model overview

GREB is a conceptual climate model. It solves energy and moisture budgets on a fixed 3.75° × 3.75° grid (96 × 48 cells).

The model does not simulate the atmospheric circulation, clouds, soil moisture, or ocean mixed-layer depth. It uses observed seasonal climatologies for these instead. The circulation does not respond to a forcing.

This design keeps runs fast enough for many simulated years. The model still resolves where a forcing acts (Dommenget & Flöter, 2011).

## Prognostic variables

| Variable | Meaning | Unit |
|:---------|:--------|:-----|
| `Ts` | Surface temperature (land, or ocean mixed layer) | K |
| `Ta` | Atmospheric temperature | K |
| `To` | Deep-ocean temperature, the slow reservoir | K |
| `q` | Specific humidity of the atmosphere | kg/kg |

## Energy balance

The surface temperature changes with the sum of the heat fluxes into the surface:

```math
c_{surf} \frac{dT_{surf}}{dt} = F_{solar} + F_{thermal} + F_{latent} + F_{sense} + F_{ocean} + F_{correct}
```

- `c_surf`: the surface heat capacity. Over ice-free ocean, it is the ocean mixed layer. Over land, it is 2 m of soil. Where sea ice forms, the value moves from the ocean value toward the land value.
- `F_solar`: absorbed sunlight.
- `F_thermal`: longwave emission, minus back-radiation.
- `F_latent`: evaporative cooling.
- `F_sense`: turbulent heat exchange with the atmosphere.
- `F_ocean`: heat exchange with the deep ocean.
- `F_correct`: the flux correction. See [A run](@ref).

The atmospheric temperature and humidity have similar budgets. They also include transport by the circulation.

### Signs and units

Heat fluxes are in W/m². A term is **positive when it warms the layer** in that budget. For example, heat moved from the surface to the air is negative in the surface budget. It is positive in the air budget.

| Output field | Sign |
|:-------------|:-----|
| `sw`, `lwdown`, `qlat`, `qsens` | Positive into the surface |
| `lw` | Negative (the surface's own emission) |
| `olr` | Positive upward (longwave leaving to space) |

Two internal arrays keep the sign of the original code. They store the longwave emitted by the surface and by the air as negative values.

## Components

Each timestep (12 hours, 730 per year), [`time_loop!`](@ref) does the following:

1. Calls [`tendencies!`](@ref) for the radiation, hydrology, circulation, and deep-ocean terms.
2. Integrates the four prognostic fields.
3. Updates sea ice.

| Component | Function | What it computes |
|:----------|:---------|:-----------------|
| Shortwave radiation | [`SWradiation!`](@ref) | Ice cover and surface albedo, from `Ts`. Albedo rises linearly as the surface cools through a band just below freezing. Then it computes the absorbed solar flux. Cloud albedo scales with the ISCCP cloud-cover climatology. |
| Longwave radiation | [`LWradiation!`](@ref) | Atmospheric emissivity, from CO₂, water vapor, and clouds. It uses a 10-parameter log fit. Then it computes the upward and downward longwave fluxes. This component models the greenhouse effect. |
| Hydrology | [`hydro!`](@ref) | Evaporation, by a bulk formula with four variants (`Hydrology.evaporation`). Precipitation, from humidity, relative humidity, and vertical velocity (`Hydrology.rain`). The latent heat flux (Stassen et al., 2019). |
| Circulation | [`circulation!`](@ref) | Transport of `Ta` and `q` by advection, using the climatological 850 hPa winds, and by isotropic diffusion. Moisture convergence for `q`, from the vertical-velocity climatology. It runs 24 half-hour sub-steps per timestep, more near the poles. It takes about 93% of the run time. |
| Deep ocean | [`deep_ocean!`](@ref) | Heat exchange between the mixed layer (`Ts`) and the deep ocean (`To`). The exchange works by entrainment, detrainment, and turbulent mixing. |
| Sea ice | [`seaice!`](@ref) | The surface heat capacity where sea ice forms. The latent heat of freezing is neglected. |
| Forcing | [`forcing`](@ref) | The CO₂ and solar multiplier for the current timestep. It comes from the scenario's CO₂ path and sunlight parts. |

## A run

| Phase | CO₂ | Purpose |
|:------|:----|:--------|
| Flux-correction spin-up ([`SpinUp`](@ref)`(years)` in the config) | Control | [`qflux_correction!`](@ref) derives the corrections for `Ts`, `To`, and `q`. They hold the control at the observed climatology. Without them, the model drifts by several K. |
| Control (`ctrl` years in the [`RunSpec`](@ref)) | 340 ppm. 280 ppm for the CO₂-table presets. | The reference climate. |
| Scenario (`scnr` years) | Set by [`forcing`](@ref), from the scenario. | The experiment. |

The result holds monthly means for the control and the scenario. Each one is a `MonthlyRecord`, with 15 fields.

The scenario is returned as an anomaly. Each month is the scenario minus the same calendar month of the control's final year. Orbital experiments and runs without a control are the exceptions.

See the [Tutorial](@ref) for a run. See [Configuration](@ref) for the options each component reads.

## References

- Dommenget & Flöter (2011), *Climate Dynamics* 37: 2143 - the model and its energy balance.
- Stassen, Dommenget & Loveday (2019), *Geosci. Model Dev.* 12: 425 - the hydrological cycle.
