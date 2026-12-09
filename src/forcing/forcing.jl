# The CO2 and sunlight a scenario imposes at each timestep, and where its CO2
# applies.

"""
    forcing(t::ModelTime, r::ResolvedConfig) -> (CO2, sw_solar_forcing)

The scenario's CO2 (ppm) and solar multiplier at time `t`. They come from the [`CO2Path`](@ref) 
and [`Solar`](@ref) parts. With `Processes(co2 = false)`, the CO2 is 0.

This function changes no state. The start of the scenario sets where the CO2 applies. 
[`apply_co2_mask!`](@ref) and [`apply_surface_mask!`](@ref) set it once.
"""
function forcing(t::ModelTime, r::ResolvedConfig)
    s = r.config.scenario
    co2 = r.config.processes.co2 ? _co2_at(s.co2, t, r) : 0.0f0
    return (CO2=co2, sw_solar_forcing=_solar_factor(s.solar, t))
end

_co2_at(c::ConstantCO2, t, r) = c.ppm

# The one text for a year the CO2 table lacks: `greb_model!` raises it before the
# run starts, `_co2_at` raises it at the step
function _co2_year_error(year, table)
    held = isempty(table) ? "is empty" : "holds $(minimum(keys(table)))-$(maximum(keys(table)))"
    return ArgumentError(_msg("R3", "CO2 table: no value for year $year, it $held"))
end

function _co2_at(::Union{CO2Table,CO2File}, t, r)
    haskey(r.co2_table, year(t)) || throw(_co2_year_error(year(t), r.co2_table))
    return r.co2_table[year(t)]
end

# After 2100 the ramp holds its last value
function _co2_at(::A1BRamp, t, r)
    y = year(t)
    CO2_1950 = 310.0f0
    CO2_2000 = 370.0f0
    CO2_2050 = 520.0f0
    if y <= 2000
        return CO2_1950 + 60.0f0 / 50.0f0 * (y - 1950)
    elseif y <= 2050
        return CO2_2000 + 150.0f0 / 50.0f0 * (y - 2000)
    elseif y <= 2100
        return CO2_2050 + 180.0f0 / 50.0f0 * (y - 2050)
    end
    return 700.0f0
end

_co2_at(::CO2SineWave, t, r) = 510.0f0 + 170.0f0 * cos(2.0f0 * pi_f32 * (year(t) - 13.0f0) / 30.0f0)

_co2_at(c::CO2Step, t, r) = year(t) >= c.year ? c.after : c.before

# Boreal winter is half the year: from the first step of 1 October through the
# first step of 1 April, as in the original code
const _winter_first_step = first_step_of(10, 1)
const _winter_last_step = first_step_of(4, 1)

function _co2_at(c::SeasonalCO2, t, r)
    step = step_of_year(t)
    winter = step <= _winter_last_step || step >= _winter_first_step
    return winter == (c.season === :boreal_winter) ? c.in_season : c.out_of_season
end

_solar_factor(::Union{ModernSolar,SolarTable}, t) = 1.0f0
_solar_factor(s::SolarConstant, t) = (1365.0f0 + s.offset) / 1365.0f0
_solar_factor(s::SolarCycle, t) = (1365.0f0 + s.amplitude * sin(2.0f0 * pi_f32 * year(t) / s.period)) / 1365.0f0
_solar_factor(s::EarthSunDistance, t) = (1.0f0 / (1.0f0 + 0.01f0 * s.percent))^2

"""
    apply_co2_mask!(fields::ClimateFields, mask::CO2Mask)

Sets `fields.co2_part`, the fraction of the scenario CO2 that each cell gets.
Every cell starts at 1. Cells outside a [`LatitudeMask`](@ref) band get 0.5.

[`greb_model!`](@ref) calls this at the start of the scenario. 
The spin-up and the control run use the full CO2 everywhere.

A [`SurfaceMask`](@ref) needs the control run's ice cover. [`apply_surface_mask!`](@ref) sets it.
"""
function apply_co2_mask!(fields::ClimateFields, mask::CO2Mask)
    fields.co2_part .= 1.0f0
    _latitude_mask!(fields.co2_part, mask)
    return nothing
end

_latitude_mask!(co2_part, ::CO2Mask) = co2_part

# The tropics band runs from 33.75 S to 30 N (see the original fortran code).
# In the two edge rows that are halved, every fourth longitude keeps the full CO2.
const _tropics_south = -33.75f0
const _tropics_north = 30.0f0

function _latitude_mask!(co2_part, m::LatitudeMask)
    south = findall(<(0), lat_grid)
    tropics = findall(lat -> _tropics_south < lat < _tropics_north, lat_grid)
    if m.band === :nh
        co2_part[:, south] .= 0.5f0
    elseif m.band === :sh
        co2_part[:, setdiff(1:ydim, south)] .= 0.5f0
    elseif m.band === :tropics
        co2_part[:, setdiff(1:ydim, tropics)] .= 0.5f0
        co2_part[4:4:xdim, [first(tropics) - 1, last(tropics) + 1]] .= 1.0f0
    else
        co2_part[:, tropics] .= 0.5f0
        co2_part[4:4:xdim, [first(tropics), last(tropics)]] .= 1.0f0
    end
    return co2_part
end

"""
    apply_surface_mask!(fields::ClimateFields, mask::CO2Mask, icmn_ctrl)

Sets `fields.co2_part` for a [`SurfaceMask`](@ref). It uses the control run's monthly ice cover, 
`icmn_ctrl`. The array has size `xdim × ydim × 12` and comes from [`ice_climatology`](@ref). 
The function takes the annual mean of each cell. A cell with an annual mean of 0.5 or more counts as ice.

- `:ocean` halves the CO2 over land and over ice.
- `:land_ice` halves the CO2 over ice-free ocean.

For every other mask, this function does nothing.
"""
apply_surface_mask!(fields::ClimateFields, ::CO2Mask, icmn_ctrl) = nothing

function apply_surface_mask!(fields::ClimateFields, mask::SurfaceMask, icmn_ctrl)
    # Annual-mean ice cover, not month 1
    icmn_ctrl1 = dropdims(sum(icmn_ctrl, dims=3), dims=3) ./ size(icmn_ctrl, 3)
    land = is_land.(fields.z_topo)
    ice = icmn_ctrl1 .>= 0.5f0

    if mask.surface === :ocean
        @. fields.co2_part = ifelse(land | ice, 0.5f0, 1.0f0)
    else
        @. fields.co2_part = ifelse(land | ice, 1.0f0, 0.5f0)
    end
    return nothing
end
