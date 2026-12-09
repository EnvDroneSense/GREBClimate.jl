# A full model configuration, and the named experiments as presets of it.

"""
    Config(; scenario=Scenario(), processes=Processes(), hydrology=Hydrology(),
             corrections=SpinUp(3))

Everything a run needs except its length ([`RunSpec`](@ref)) and the data.
The parts are the experiment ([`Scenario`](@ref)), the physics that runs
([`Processes`](@ref)), the hydrology scheme ([`Hydrology`](@ref)) and the
flux corrections ([`Corrections`](@ref)). The default is the full model
under constant 340 ppm CO₂. Build named experiments with [`preset`](@ref).
"""
Base.@kwdef struct Config
    scenario::Scenario = Scenario()
    processes::Processes = Processes()
    hydrology::Hydrology = Hydrology()
    corrections::Corrections = SpinUp(3)
end

"""
    RunSpec(; ctrl=1, scnr=1)

Run lengths in years for [`greb_model!`](@ref): `ctrl` (control run) and
`scnr` (scenario run), each 0 or more. The spin-up length is part of the
configuration ([`SpinUp`](@ref)).

```jldoctest
julia> RunSpec(ctrl = 10, scnr = 30)
RunSpec(10, 30)
```
"""
Base.@kwdef struct RunSpec
    ctrl::Int = 1
    scnr::Int = 1
    function RunSpec(ctrl::Integer, scnr::Integer)
        (ctrl >= 0 && scnr >= 0) ||
            throw(ArgumentError("RunSpec: got ctrl = $ctrl, scnr = $scnr, expected years >= 0"))
        return new(ctrl, scnr)
    end
end

# The scenario of each named experiment.
# CO2-table runs (IPCC tables, historical, a user file) and A1B start from a
# 280 ppm control. Orbital runs start in year 1 and return absolute values.
const _TABLE = (control_co2=280,)
const _ORBITAL = (start_year=1, output=:absolute)
const _PRESET_SCENARIOS = Dict{Symbol,Scenario}(
    :full_model => Scenario(),
    :co2_double => Scenario(co2=ConstantCO2(680)),
    :co2_quadruple => Scenario(co2=ConstantCO2(1360)),
    :co2_10x => Scenario(co2=ConstantCO2(3400)),
    :co2_half => Scenario(co2=ConstantCO2(170)),
    :co2_zero => Scenario(co2=ConstantCO2(0)),
    :co2_sine_wave => Scenario(co2=CO2SineWave()),
    :co2_abrupt_reverse => Scenario(co2=CO2Step(680, 340, 1980)),
    :a1b => Scenario(; co2=A1BRamp(), _TABLE...),
    :solar_plus27 => Scenario(solar=SolarConstant(27)),
    :solar_cycle_11yr => Scenario(solar=SolarCycle(1, 11)),
    :paleo_231kyr => Scenario(co2=ConstantCO2(200), solar=SolarTable(:paleo)),
    :paleo_solar_modern_co2 => Scenario(solar=SolarTable(:paleo)),
    :modern_solar_paleo_co2 => Scenario(co2=ConstantCO2(200)),
    :obliquity => Scenario(; solar=SolarTable(:obliquity), _ORBITAL...),
    :eccentricity => Scenario(; solar=SolarTable(:eccentricity), _ORBITAL...),
    :earth_sun_distance => Scenario(; solar=EarthSunDistance(0), _ORBITAL...),
    :elnino => Scenario(surface=BoundaryAnomaly(:elnino)),
    :lanina => Scenario(surface=BoundaryAnomaly(:lanina)),
    :rcp85_boundary => Scenario(surface=BoundaryAnomaly(:cmip5_rcp85)),
    :rcp85 => Scenario(; co2=CO2Table(:rcp85), _TABLE...),
    :rcp26 => Scenario(; co2=CO2Table(:rcp26), _TABLE...),
    :rcp45 => Scenario(; co2=CO2Table(:rcp45), _TABLE...),
    :rcp60 => Scenario(; co2=CO2Table(:rcp60), _TABLE...),
    :ssp119 => Scenario(; co2=CO2Table(:ssp119), _TABLE...),
    :ssp126 => Scenario(; co2=CO2Table(:ssp126), _TABLE...),
    :ssp245 => Scenario(; co2=CO2Table(:ssp245), _TABLE...),
    :ssp460 => Scenario(; co2=CO2Table(:ssp460), _TABLE...),
    :ssp585 => Scenario(; co2=CO2Table(:ssp585), _TABLE...),
    :historical_co2 => Scenario(; co2=CO2Table(:hist), start_year=1850, _TABLE...),
    :custom_co2 => Scenario(; co2=CO2File(""), _TABLE...),
    :sst_plus1 => Scenario(surface=SSTOffset(1)),
    :regional_co2_nh => Scenario(co2=ConstantCO2(680), co2_mask=LatitudeMask(:nh)),
    :regional_co2_sh => Scenario(co2=ConstantCO2(680), co2_mask=LatitudeMask(:sh)),
    :regional_co2_tropics => Scenario(co2=ConstantCO2(680), co2_mask=LatitudeMask(:tropics)),
    :regional_co2_extratropics => Scenario(co2=ConstantCO2(680), co2_mask=LatitudeMask(:extratropics)),
    :regional_co2_ocean => Scenario(co2=ConstantCO2(680), co2_mask=SurfaceMask(:ocean)),
    :regional_co2_land_ice => Scenario(co2=ConstantCO2(680), co2_mask=SurfaceMask(:land_ice)),
    :regional_co2_winter => Scenario(co2=SeasonalCO2(680, 340, :boreal_winter)),
    :regional_co2_summer => Scenario(co2=SeasonalCO2(680, 340, :boreal_summer)),
    # Deconstruction experiments: switch processes off with `processes`
    :decon_mean_climate => Scenario(),
    :decon_2xco2 => Scenario(co2=ConstantCO2(680))
)

"""
    preset_names()

The names [`preset`](@ref) accepts, sorted.
"""
preset_names() = sort!(collect(keys(_PRESET_SCENARIOS)))

# Presets whose physics differs from the default Config (see `preset`). 
# With the fitted rain scheme and moisture convergence a switched-off 
# process can make a deconstruction run diverge.
const _PRESET_PHYSICS = Dict{Symbol,NamedTuple}(
    :decon_mean_climate => (processes=Processes(moisture_convergence=false),
        hydrology=mscm_hydrology(), corrections=Stored()),
    :decon_2xco2 => (processes=Processes(moisture_convergence=false), hydrology=mscm_hydrology())
)

"""
    preset(name; processes=nothing, hydrology=nothing, corrections=nothing,
           index=nothing, percent=nothing, path=nothing) -> Config

Return the [`Config`](@ref) of a named experiment. [`preset_names`](@ref) lists the names.

Options:

- `processes`, `hydrology`: change the preset's physics. A NamedTuple such as
  `(ocean = :none,)` changes only the listed options. A [`Processes`](@ref) or
  [`Hydrology`](@ref) value replaces the whole setting.
- `index`: the table row for `:obliquity` and `:eccentricity`. The default is the
  row nearest today. See [`SolarTable`](@ref).
- `percent`: the distance change for `:earth_sun_distance`.
- `path`: the CO2 file for `:custom_co2`.

A keyword that the preset does not use raises an `ArgumentError`.

Most presets use the default physics with a 3-year [`SpinUp`](@ref). The two
deconstructions are the exception. They use the MSCM physics
([`mscm_hydrology`](@ref), with `moisture_convergence = false`), which their
switches were designed for.

- `:decon_mean_climate`: the mean-climate deconstruction. Run it with
  `RunSpec(scnr = 0)`. It uses the [`Stored`](@ref) corrections, so a switched-off
  process changes the climate.
- `:decon_2xco2`: the 2×CO2-response deconstruction.

```jldoctest
julia> preset(:co2_double).scenario.co2
ConstantCO2(680.0f0)
```
"""
function preset(name::Symbol; processes::Union{Processes,NamedTuple,Nothing}=nothing,
        hydrology::Union{Hydrology,NamedTuple,Nothing}=nothing, corrections::Union{Corrections,Nothing}=nothing,
        index::Union{Integer,Nothing}=nothing, percent::Union{Real,Nothing}=nothing,
        path::Union{AbstractString,Nothing}=nothing)
    haskey(_PRESET_SCENARIOS, name) ||
        throw(ArgumentError("preset: got :$name, expected $(_list(preset_names()))"))
    s = _PRESET_SCENARIOS[name]
    uses_index = s.solar isa SolarTable && s.solar.kind !== :paleo
    for (kw, value, used) in ((:index, index, uses_index), (:percent, percent, s.solar isa EarthSunDistance),
        (:path, path, s.co2 isa CO2File))
        value === nothing || used || throw(ArgumentError("preset :$name does not use the keyword `$kw`"))
    end
    uses_index && index !== nothing && (s = _with(s; solar=SolarTable(s.solar.kind, index)))
    s.solar isa EarthSunDistance && (s = _with(s; solar=EarthSunDistance(something(percent, 0))))
    s.co2 isa CO2File && (s = _with(s; co2=CO2File(something(path, ""))))
    defaults = get(_PRESET_PHYSICS, name, (;))
    processes = _change(get(defaults, :processes, Processes()), processes)
    hydrology = _change(get(defaults, :hydrology, Hydrology()), hydrology)
    corrections = something(corrections, get(defaults, :corrections, SpinUp(3)))
    return Config(; scenario=s, processes, hydrology, corrections)
end

_change(default, new) = new
_change(default, ::Nothing) = default
function _change(default::T, new::NamedTuple) where {T}
    for k in keys(new)
        k in fieldnames(T) || throw(ArgumentError("$(nameof(T)): got option :$k, expected $(_list(fieldnames(T)))"))
    end
    return _with(default; new...)
end

_with(s::T; kw...) where {T} = T(; (f => getfield(s, f) for f in fieldnames(T))..., kw...)
