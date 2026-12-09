# GREBClimate.jl

A Julia translation of the **Globally Resolved Energy Balance (GREB)** climate model, originally developed by Dietmar Dommenget and colleagues at Monash University.

It runs on a fixed 96 × 48 grid with a 12-hour step. 
The [Model overview](@ref) explains its components.

## Installation

Requires Julia 1.10 or later.

```julia
using Pkg
Pkg.add("GREBClimate")
```

Or, working from a clone:

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

The model needs a 439 MB input dataset (a 321 MB download), which [`greb_data_dir`](@ref) downloads and caches on first use; see [Input data](@ref).

## Where to go next

| Page | Read it to |
|:-----|:-----------|
| [Tutorial](@ref) | Load the data, set up an experiment, run it, and read the result. |
| [Ensembles](@ref) | Run many configurations side by side (experimental). |
| [Input data](@ref) | Find out where the dataset comes from, how the model finds it, and how it is laid out. |
| [Model overview](@ref) | Learn what the model computes and how a run is structured. |
| [Time and calendar](@ref) | Learn the model calendar and the time value of a run. Learn what the time system does not do yet. |
| [Plots and notebook](@ref) | Use the `viz/` plotting toolbox, read the plots, and use the Pluto explorer. |
| [Configuration](@ref) | Learn the parts of a configuration, their options, and the experiment presets. |
| [Troubleshooting](@ref) | Help page for some of the error codes |
| [API Reference](@ref) | Look up every exported function and type. |
