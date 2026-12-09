# Ensembles

!!! warning "Experimental"
    [`run_ensemble`](@ref) is experimental. Its keywords and the way it handles members can change in a minor release. The results of each member do not change: a member gives the result it would give when run alone.

An ensemble runs a list of [`Config`](@ref) objects with the same [`RunSpec`](@ref), several at a time. [`run_ensemble`](@ref) returns one entry for each config, in the same order.

## A first ensemble

The function that you pass first runs on each result inside its task. Only the value that this function returns is kept. This keeps the memory use low.

```julia
fields = load_climatology(jld2_dir)
configs = [preset(:co2_double; hydrology = (evaporation = e,))
           for e in (:original, :skin, :skin_gust)]
warming = run_ensemble(RunSpec(ctrl = 1, scnr = 30), configs;
                       fields = fields, jld2_dir = jld2_dir) do result
    sum(global_mean(rec.Ts) for rec in result.scnr[end-11:end]) / 12
end
```

Without the function, each entry is the whole result.

## Keywords

| Keyword | Meaning |
|:--------|:--------|
| `fields` | The loaded [`ClimateFields`](@ref). The call does not change it. |
| `jld2_dir` | The dataset directory, as for [`greb_model!`](@ref). |
| `ntasks` | The number of members that run at the same time. The default is the number of threads. It is never more than the number of members. |
| `logger` | Where the progress lines of the members go. The default discards them. Pass `Base.current_logger()` to see them. |
| `kwargs` | Passed to every `greb_model!` call, for example `allow_uninitialized`. |

An `observer` in `kwargs` is shared by all members. Several tasks call it at the same time.

## Parallel runs and memory

Start Julia with several threads, for example `julia -t 8,0`. The members then run in parallel. The gain depends on the machine.

Each task uses its own copy of `fields`. A copy takes about 370 MB, so `ntasks` copies take `ntasks` times that. Check the free memory before you raise `ntasks`. A copy serves one member after another.

## Things to know

- A member whose physics differs from the stored flux corrections needs its own [`SpinUp`](@ref). The stored corrections fit only the configuration that they were computed for.
- A member can leave the physical range without becoming NaN or Inf. The run does not flag this. Check the range in the function that you pass first, or use `GREBClimate.RangeCheck()`.
- If a member throws, the other members finish. Then the error is thrown again.

## Plot the members

`plot_members` takes plain numbers, for example the values that the function above returns. The [Examples](examples.md) page shows a full ensemble that switches off one process at a time. See [Plots](viz/plots.md) for the plot.
