# Time and calendar

```@meta
DocTestSetup = :(using GREBClimate)
```

The model has no dates and no clock. One value, a [`ModelTime`](@ref), records where a run is. The day, the month, the year, and the climatology slice are all calculated from it.

## The calendar

| Unit | Length |
|:-----|:-------|
| Step | 12 hours |
| Day | 2 steps |
| Month | 28 to 31 days. February always has 28 days. |
| Year | 365 days, or 730 steps ([`nstep_yr`](@ref)). There are no leap years. |

Step 1 is the first half of 1 January.

Every input climatology is one repeating year of 730 slices. At each step, the model reads slice `step_of_year`.

Real dates are converted to this calendar before they reach the model. The model never converts a date itself.

```jldoctest time
julia> t = ModelTime(GREBClimate.scenario, 1950, 1000);

julia> step_of_year(t), day_of_year(t), GREBClimate.month(t), GREBClimate.year(t)
(270, 135, 5, 1951)

julia> decimal_year(t)
1951.368493150685
```

[`step_of_year`](@ref), [`day_of_year`](@ref), [`month_of_step`](@ref) and [`decimal_year`](@ref) also take a plain step number.

## Run phases

A run has up to three phases. Each starts on 1 January and counts its steps from 1.

| Phase | Start year | Notes |
|:------|:-----------|:------|
| `GREBClimate.spinup` | 1970 | The flux-correction spin-up. Its log line counts `spin-up year 1, 2, ...` |
| `GREBClimate.control` | 1970 | The year is a label; nothing in the control depends on it |
| `GREBClimate.scenario` | `Scenario(start_year = ...)`, 1950 by default | The year sets the CO₂ path and the solar cycle |

The scenario does not continue from the control. Both start from the same initial state.
A start year can be any whole number. This includes 0 and negative years.

[`greb_model!`](@ref) returns the time of every record next to the records:

```julia
result.scnr_time[1]    # (year = 1950, month = 1)
```

An observer reads the time of the step from `view.time`.

## Where the stored year sits in the real year

The climatologies carry no dates. By label, slice 1 is the first half of 1 January and slice 730 the second half of 31 December.

The stored insolation table can be checked against an analytic calculation. The calculation uses the modern orbit, with the vernal equinox on day 80. The two agree best when one is shifted by 1.5 days against the other. The shift gives 5.5 W/m² rms. Without a shift, the rms is 6.7 W/m². The stored year is therefore aligned with the real year to within about two days, not to the step.

!!! warning "Inputs with real dates"
    An input such as an eruption date should not rely on an alignment finer than two days.

## Not built

The time value was designed so that the following features need no change to the physics. None of them exists yet.

| Feature | What it would take |
|:--------|:-------------------|
| Start a run on another day | The phase would begin at a step other than 1. The output would need a rule for the partial first month |
| Continue a stopped run | The time part is one `ModelTime`. The model state, monthly sums and surface heat capacity would have to be saved with it |
| CO₂ or sunlight that changes within the year | `decimal_year(t)` is available. Today, every forcing reads the whole-number year. The exception is [`SeasonalCO2`](@ref), which reads the step of the year |
| Random draws that repeat in a continued run | A draw can be keyed on the phase and the step |
| Another step length | Two places change: the steps per day, and the map from time to climatology slice. The 730 slices of the dataset are the binding limit |
