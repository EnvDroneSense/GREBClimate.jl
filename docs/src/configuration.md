# Configuration

```@meta
DocTestSetup = :(using GREBClimate)
```

A run is described by a [`Config`](@ref) and its length by a [`RunSpec`](@ref). Build a `Config` from a named experiment with [`preset`](@ref), or from its parts:

| Part | Type | Decides |
|:-----|:-----|:--------|
| `scenario` | [`Scenario`](@ref) | The experiment sets the CO₂ path and where it applies, sunlight, surface forcing, control CO₂, start year, and output form |
| `processes` | [`Processes`](@ref) | Which physical processes run, each with a stated meaning when off |
| `hydrology` | [`Hydrology`](@ref) | The evaporation and rain scheme |
| `corrections` | [`Corrections`](@ref) | How the flux corrections are obtained: [`SpinUp`](@ref)`(years)`, [`Stored`](@ref)`()`, [`NoCorrections`](@ref)`()` |

```julia
config = preset(:co2_double)                                    # a named experiment
config = preset(:co2_double; processes = (clouds = :uniform,))  # with one process changed
config = Config(scenario = Scenario(co2 = ConstantCO2(500)))    # from parts
```

Every part validates its options when it is built, so a misspelled option fails at once instead of being ignored. The option tables below are the types' own documentation.

## Presets

[`preset_names`](@ref)`()` lists them. The tables are generated from the presets and show only what differs from the default: [`Scenario`](@ref) (340 ppm everywhere, modern sunlight, no surface forcing, control at 340 ppm, start in 1950, output as an anomaly), default physics and `SpinUp(3)`. A preset that changes several things is listed under the first group that applies.

```@eval
using GREBClimate, Markdown
d = Scenario()
val(x) = "`" * replace(repr(x), "GREBClimate." => "", r"(\d)\.0f0" => s"\1", r"(\d)f0" => s"\1") * "`"
function changes(p)
    c = preset(p)
    s = c.scenario
    out = [f => val(getfield(s, f)) for f in fieldnames(Scenario) if getfield(s, f) != getfield(d, f)]
    c.processes == Processes() || push!(out, :processes => "changed")
    c.hydrology == Hydrology() || push!(out, :hydrology => c.hydrology == mscm_hydrology() ? "MSCM" : "changed")
    c.corrections == SpinUp(3) || push!(out, :corrections => val(c.corrections))
    return out
end
list(cs) = isempty(cs) ? "-" : join(("`$k` = $v" for (k, v) in cs), ", ")
groups = ["CO₂" => :co2, "Sunlight" => :solar, "Surface" => :surface, "Physics" => :processes]
group(p) = findfirst(g -> haskey(Dict(changes(p)), g.second), groups)
tables = map(enumerate(groups)) do (i, (title, key))
    rows = map(filter(p -> group(p) == i, collect(preset_names()))) do p
        cs = changes(p)
        "| `:$p` | $(Dict(cs)[key]) | $(list(filter(c -> c.first != key, cs))) |"
    end
    "**$title**\n\n| Preset | $title | Also changes |\n|:--|:--|:--|\n" * join(rows, "\n")
end
defaults = ["`:$p`" for p in preset_names() if isempty(changes(p))]
# A preset that fits no group would drop out of the page: fail the build instead.
@assert all(p -> isempty(changes(p)) || group(p) !== nothing, preset_names())
Markdown.parse("Default, no changes: " * join(defaults, ", ") * ".\n\n" * join(tables, "\n\n"))
```

Four presets take a parameter.

| Preset | Parameter | Sets |
|:-------|:----------|:-----|
| `:obliquity` | `index` | The table row. Default: the row nearest today. |
| `:eccentricity` | `index` | The table row. Default: the row nearest today. |
| `:earth_sun_distance` | `percent` | The change in Earth-Sun distance. |
| `:custom_co2` | `path` | The CO₂ file. |

Use them like this: `preset(:obliquity; index = ...)`.

`:decon_mean_climate` is the mean-climate deconstruction. Switch processes off with `processes = (...)`. Run it with `RunSpec(scnr = 0)`.

The stored corrections stay fixed. So a switched-off process changes the climate. A spin-up would recompute the corrections for each setup. Each setup would then return to the observed climate.

`:decon_2xco2` is the 2×CO₂-response deconstruction. Both deconstruction presets use the MSCM physics: `mscm_hydrology()`, with no moisture convergence.

!!! warning "Deconstruction switches need the MSCM physics"
    With the default hydrology some switches make the run diverge, for example `vapor_diffusion = false` on the stored corrections or `humidity = :uniform`.

## Writing a scenario from parts

A [`Scenario`](@ref) combines one part of each kind; any combination runs.

```jldoctest scenario
julia> s = Scenario(co2 = CO2Step(340, 680, 2000), solar = SolarCycle(2, 11), control_co2 = 340);

julia> r = resolve(Config(scenario = s));

julia> at(year) = ModelTime(GREBClimate.scenario, year, 1);   # the first step of a year

julia> forcing(at(1999), r).CO2, forcing(at(2000), r).CO2
(340.0f0, 680.0f0)
```

| Kind | Options |
|:-----|:--------|
| CO₂ path ([`CO2Path`](@ref)) | [`ConstantCO2`](@ref), [`CO2Table`](@ref), [`CO2File`](@ref), [`A1BRamp`](@ref), [`CO2SineWave`](@ref), [`CO2Step`](@ref), [`SeasonalCO2`](@ref) |
| Where it applies ([`CO2Mask`](@ref)) | [`UniformMask`](@ref), [`LatitudeMask`](@ref), [`SurfaceMask`](@ref) |
| Sunlight ([`Solar`](@ref)) | [`ModernSolar`](@ref), [`SolarConstant`](@ref), [`SolarCycle`](@ref), [`SolarTable`](@ref), [`EarthSunDistance`](@ref) |
| Surface ([`SurfaceForcing`](@ref)) | [`NoSurfaceForcing`](@ref), [`BoundaryAnomaly`](@ref), [`SSTOffset`](@ref) |

A scenario that reads a table ([`CO2Table`](@ref), [`CO2File`](@ref), [`SolarTable`](@ref)) loads it when the configuration is resolved: [`greb_model!`](@ref) does this itself, from its `jld2_dir`.

To compare several configurations, pass them as a list to [`run_ensemble`](@ref); the [Ensembles](@ref) page shows how.

## Configuration types

```@autodocs
Modules = [GREBClimate]
Pages = ["config/presets.jl", "config/processes.jl", "config/scenario.jl", "config/resolve.jl"]
```

