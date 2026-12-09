# What a scenario imposes: the CO2 path and where it applies, the sun, a surface
# forcing, the control CO2, the calendar start and the output form.

"""
    CO2Path

The scenario's CO2 concentration over time: [`ConstantCO2`](@ref),
[`CO2Table`](@ref), [`CO2File`](@ref), [`A1BRamp`](@ref),
[`CO2SineWave`](@ref), [`CO2Step`](@ref), [`SeasonalCO2`](@ref).
"""
abstract type CO2Path end

# The emissivity fit takes a logarithm of the CO2 concentration: a negative or
# non-finite value gives a NaN run without an error
function _check_ppm(name, ppm)
    (isfinite(ppm) && ppm >= 0) ||
        throw(ArgumentError("$name: got $ppm, expected a finite CO2 concentration >= 0 ppm"))
    return ppm
end

function _check_finite(name, value)
    isfinite(value) || throw(ArgumentError("$name: got $value, expected a finite number"))
    return value
end

# The option sets that the constructors, the loaders and the pack list share
const _SOLAR_TABLE_KINDS = (:paleo, :obliquity, :eccentricity)
const _BOUNDARY_ANOMALY_SOURCES = (:cmip5_rcp85, :elnino, :lanina)

"""
    ConstantCO2(ppm)

The same CO2 concentration for the whole scenario.
"""
struct ConstantCO2 <: CO2Path
    ppm::Float32
    ConstantCO2(ppm::Real) = new(_check_ppm(:ppm, ppm))
end

"""
    CO2Table(key)

CO2 per year from the dataset's IPCC table `key`: `:rcp26`, `:rcp45`, `:rcp60`,
`:rcp85`, `:ssp119`, `:ssp126`, `:ssp245`, `:ssp460`, `:ssp585` or `:hist`
(1850-2017).
"""
struct CO2Table <: CO2Path
    key::Symbol
end

"""
    CO2File(path)

CO2 per year from a text file of `year ppm` lines (see
[`load_co2_custom`](@ref)).
"""
struct CO2File <: CO2Path
    path::String
end

"""
    A1BRamp()

The SRES A1B path: 310 ppm in 1950, 370 in 2000, 520 in 2050, 700 in 2100,
linear in between; 700 ppm after 2100.
"""
struct A1BRamp <: CO2Path end

"""
    CO2SineWave()

340 to 680 ppm in a 30-year cosine cycle: `510 + 170 cos(2π (year - 13) / 30)`.
"""
struct CO2SineWave <: CO2Path end

"""
    CO2Step(before, after, year)

`before` ppm until `year`, `after` ppm from `year` on.
"""
struct CO2Step <: CO2Path
    before::Float32
    after::Float32
    year::Int
    CO2Step(before::Real, after::Real, year::Integer) = new(_check_ppm(:before, before), _check_ppm(:after, after), year)
end

"""
    SeasonalCO2(in_season, out_of_season, season)

`in_season` ppm during `season`, `out_of_season` ppm for the rest of the year.
Each season is half the year: `:boreal_winter` is steps 547-730 and 1-181 (1
October to the first step of 1 April), `:boreal_summer` the steps between.
"""
struct SeasonalCO2 <: CO2Path
    in_season::Float32
    out_of_season::Float32
    season::Symbol
    function SeasonalCO2(in_season, out_of_season, season::Symbol)
        _check_option(:season, season, (:boreal_winter, :boreal_summer))
        return new(_check_ppm(:in_season, in_season), _check_ppm(:out_of_season, out_of_season), season)
    end
end

"""
    CO2Mask

Where the scenario CO2 applies. Elsewhere, each cell gets half of it (the
regional 2×CO2 experiments): [`UniformMask`](@ref), [`LatitudeMask`](@ref),
[`SurfaceMask`](@ref). A mask acts on the scenario only. The spin-up and the
control run use the control CO2 everywhere.
"""
abstract type CO2Mask end

"""
    UniformMask()

The scenario CO2 applies everywhere.
"""
struct UniformMask <: CO2Mask end

"""
    LatitudeMask(band)

The scenario CO2 applies in `band`: `:nh`, `:sh`, `:tropics` or `:extratropics`.
"""
struct LatitudeMask <: CO2Mask
    band::Symbol
    function LatitudeMask(band::Symbol)
        _check_option(:band, band, (:nh, :sh, :tropics, :extratropics))
        return new(band)
    end
end

"""
    SurfaceMask(surface)

The scenario CO2 applies over `:ocean` or over `:land_ice`. The control run's annual-mean 
ice cover defines these regions. A scenario with this mask needs a control run.
`RunSpec(ctrl = 0)` raises a `ArgumentError`.
"""
struct SurfaceMask <: CO2Mask
    surface::Symbol
    function SurfaceMask(surface::Symbol)
        _check_option(:surface, surface, (:ocean, :land_ice))
        return new(surface)
    end
end

"""
    Solar

The incoming sunlight: [`ModernSolar`](@ref), [`SolarConstant`](@ref),
[`SolarCycle`](@ref), [`SolarTable`](@ref), [`EarthSunDistance`](@ref).
"""
abstract type Solar end

"""
    ModernSolar()

Present-day insolation from the dataset.
"""
struct ModernSolar <: Solar end

"""
    SolarConstant(offset)

The solar constant raised from 1365 by `offset` W/m².
"""
struct SolarConstant <: Solar
    offset::Float32
    SolarConstant(offset::Real) = new(_check_finite(:offset, offset))
end

"""
    SolarCycle(amplitude, period)

The solar constant varying as `1365 + amplitude sin(2π year / period)` W/m².
"""
struct SolarCycle <: Solar
    amplitude::Float32
    period::Float32
    # `period` divides the year in the solar factor
    function SolarCycle(amplitude::Real, period::Real)
        (isfinite(period) && period > 0) ||
            throw(ArgumentError("SolarCycle period: got $period, expected a finite number of years > 0"))
        return new(_check_finite(:amplitude, amplitude), period)
    end
end

"""
    SolarTable(kind, index)

Insolation from the dataset's solar scenario tables. Set `kind` to `:paleo` (231
kyr ago), `:obliquity` or `:eccentricity`. Set `index` to pick the table row. For
obliquity, row `k` is `-25 + k/2` degrees (`k` = 0, 5, ..., 230). For eccentricity 
row `k` is `-0.30 + 0.01k` (`k` = 0, ..., 60). A negative value puts perihelion in July). 
The default is the row nearest the present-day orbit: row 95 (22.5°) for obliquity and 
32 (0.02) for eccentricity.
"""
struct SolarTable <: Solar
    kind::Symbol
    index::Int
    function SolarTable(kind::Symbol, index::Integer=get(_MODERN_ROW, kind, 0))
        _check_option(:kind, kind, _SOLAR_TABLE_KINDS)
        return new(kind, index)
    end
end

const _MODERN_ROW = Dict(:obliquity => 95, :eccentricity => 32)

"""
    EarthSunDistance(percent)

The Earth-Sun distance changed by `percent` percent of today's (positive is
further away). Insolation scales with the inverse square, so `percent = 1` gives
about 2 % less sunlight. (`percent` > -100)
"""
struct EarthSunDistance <: Solar
    percent::Float32
    function EarthSunDistance(percent::Real)
        (isfinite(percent) && percent > -100) ||
            throw(ArgumentError("EarthSunDistance percent: got $percent, expected a finite number > -100"))
        return new(percent)
    end
end

"""
    SurfaceForcing

A forcing imposed on the surface during the scenario:
[`NoSurfaceForcing`](@ref), [`BoundaryAnomaly`](@ref), [`SSTOffset`](@ref).
"""
abstract type SurfaceForcing end

"""
    NoSurfaceForcing()

No imposed surface forcing.
"""
struct NoSurfaceForcing <: SurfaceForcing end

"""
    BoundaryAnomaly(source)

Anomalies of surface temperature, winds and vertical velocity added to the
climatology for the scenario, and the surface temperature is held at the
result. `source` is `:cmip5_rcp85`, `:elnino` or `:lanina`.
"""
struct BoundaryAnomaly <: SurfaceForcing
    source::Symbol
    function BoundaryAnomaly(source::Symbol)
        _check_option(:source, source, _BOUNDARY_ANOMALY_SOURCES)
        return new(source)
    end
end

"""
    SSTOffset(offset)

Ocean surface temperature held at the climatology plus `offset` K, with CO2 at its
control value.
"""
struct SSTOffset <: SurfaceForcing
    offset::Float32
    SSTOffset(offset::Real) = new(_check_finite(:offset, offset))
end

"""
    Scenario(; co2=ConstantCO2(340), co2_mask=UniformMask(), solar=ModernSolar(),
               surface=NoSurfaceForcing(), control_co2=340, start_year=1950, output=:anomaly)

What an experiment imposes. `control_co2` is the CO2 of the spin-up and the
control run; `co2` the scenario's. `start_year` is the calendar year the
scenario starts in; `output` is `:anomaly` (each month minus the control's
final year) or `:absolute`.
"""
struct Scenario
    co2::CO2Path
    co2_mask::CO2Mask
    solar::Solar
    surface::SurfaceForcing
    control_co2::Float32
    start_year::Int
    output::Symbol
    Scenario(co2, co2_mask, solar, surface, control_co2, start_year, output) = new(co2, co2_mask, solar, surface, _check_ppm(:control_co2, control_co2), start_year, output)
end

function Scenario(; co2=ConstantCO2(340), co2_mask=UniformMask(), solar=ModernSolar(),
        surface=NoSurfaceForcing(), control_co2=340, start_year=1950, output=:anomaly)
    _check_option(:output, output, (:anomaly, :absolute))
    return Scenario(co2, co2_mask, solar, surface, control_co2, start_year, output)
end
