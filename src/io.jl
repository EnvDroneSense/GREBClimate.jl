# JLD2 cannot open one file from several tasks at once: runs side by side
# take this lock around every open.
const _JLD2_LOCK = ReentrantLock()

# The dataset files the loaders read, without the ".jld2" ending, keyed by the
# `ClimateFields` array each one fills. The dataset tools keep their own list
# (`tools/dataset/fields.jl`); a test checks that it holds every file named here.
const _STATIC_FILES = (z_topo="global.topography", glacier="greb.glaciers")
const _CLIMATOLOGY_FILES = (
    ncep=(Ts_clim="ncep.tsurf.1948-2007.clim", u_clim="ncep.zonal_wind.850hpa.clim",
        v_clim="ncep.meridional_wind.850hpa.clim", q_clim="ncep.atmospheric_humidity.clim",
        soil_wetness_clim="ncep.soil_moisture.clim"),
    # ERA-Interim has no soil moisture file; it uses the NCEP one
    era=(Ts_clim="erainterim.tsurf.1979-2015.clim", u_clim="erainterim.zonal_wind.850hpa.clim",
        v_clim="erainterim.meridional_wind.850hpa.clim", q_clim="erainterim.atmospheric_humidity.clim",
        soil_wetness_clim="ncep.soil_moisture.clim")
)
const _COMMON_CLIMATOLOGY_FILES = (
    cloud_clim="isccp.cloud_cover.clim", mld_clim="woce.ocean_mixed_layer_depth.clim",
    To_clim="Tocean.clim", omega_clim="erainterim.omega.vertmean.clim",
    omega_std_clim="erainterim.omega_std.vertmean.clim", wind_speed_clim="erainterim.windspeed.850hpa.clim"
)
const _SOLAR_FILE = "solar_radiation.clim"
# The file of each anomaly of a boundary-anomaly source
function _boundary_anomaly_files(source::Symbol)
    _check_option(:source, source, _BOUNDARY_ANOMALY_SOURCES)
    file(variable) = source === :cmip5_rcp85 ? "cmip5.$variable.rcp85.ensmean.forcing" :
                     "erainterim.$variable.$source.forcing"
    return (Ts_clim=file("tsurf"), u_clim=file("zonal.wind"), v_clim=file("meridional.wind"),
        omega_clim=file("omega"), wind_speed_clim=file("windspeed"))
end
# The combined file `climatology/flux_corrections.jld2`: its keys, by the array each fills
const _FLUX_CORRECTION_KEYS = (Ts_flux_correction="Tsurf_flux_correction", q_flux_correction="vapour_flux_correction",
    To_flux_correction="Tocean_flux_correction")
# Files that hold several tables each and are read by their own loaders
const _COMBINED_FILES = ("flux_corrections", "ipcc_scenarios", "solar_paleo", "solar_eccentricity", "solar_obliquity")

"""
    dataset_field_files() -> Set{String}

Names (without `.jld2`) of the single-field files the loaders read: the two
static fields, the solar table, the climatologies of both datasets and the
anomaly files. The dataset tools must convert and package at least these.
"""
function dataset_field_files()
    names = Set{String}(values(_STATIC_FILES))
    push!(names, _SOLAR_FILE)
    for files in (values(_CLIMATOLOGY_FILES)..., _COMMON_CLIMATOLOGY_FILES,
        (_boundary_anomaly_files(source) for source in _BOUNDARY_ANOMALY_SOURCES)...)
        union!(names, values(files))
    end
    return names
end

"""
Throw an `ArgumentError` that counts the NaN or Inf values of `data` and names the
first one. NaN is allowed at the cells of `nan_ok`.
"""
function _check_finite_table(data, source::AbstractString; nan_ok=nothing)
    nbad = 0
    first_bad = nothing
    for i in CartesianIndices(data)
        v = data[i]
        isfinite(v) && continue
        isnan(v) && nan_ok !== nothing && nan_ok[i[1], i[2]] && continue
        nbad += 1
        first_bad === nothing && (first_bad = Tuple(i))
    end
    nbad == 0 || throw(ArgumentError("$source holds $nbad NaN or Inf values, the first at $first_bad"))
    return nothing
end

"""
Copy the table `data` read from `source` into `dest`. Broadcasting would fill
`dest` from a smaller table without an error, so the size must match. NaN is
an error, except at the cells of `nan_ok` (land cells of an ocean-only field).
"""
function _fill_checked!(dest::AbstractArray, data, source::AbstractString; nan_ok=nothing)
    size(data) == size(dest) ||
        throw(ArgumentError("$source: got a $(size(data)) table, expected $(size(dest))"))
    _check_finite_table(data, source; nan_ok)
    dest .= data
    return dest
end

# The fields that the dataset defines at ocean cells only
const _OCEAN_ONLY_FIELDS = (:mld_clim, :To_clim)

"""
Fill the arrays of `fields` named in `files` from the files in `dir`. Land
cells (`z_topo` is loaded first) may hold NaN in an ocean-only field.
"""
function _load_fields!(fields::ClimateFields, dir::AbstractString, files::NamedTuple)
    for (field, name) in pairs(files)
        path = joinpath(dir, name * ".jld2")
        land = field in _OCEAN_ONLY_FIELDS ? is_land.(fields.z_topo) : nothing
        _fill_checked!(getfield(fields, field), _read_checked(path).data, path; nan_ok=land)
    end
end

"""
The text of the error for a dataset file that is not there. A file of an
optional pack names the pack.
"""
function _missing_file_message(filepath::AbstractString)
    pack = _pack_of_file(basename(filepath))
    pack === nothing && return _msg("D1", "dataset file not found: $filepath")
    return _msg("D3", "dataset file not found: $filepath. Add pack :$pack with download_greb_pack(:$pack)")
end

"""
Throw unless the open dataset file `file` has the version these loaders read
(a file without the entry is from version 1).
"""
function _check_version(file, filepath::AbstractString)
    version = haskey(file, "dataset_version") ? Int(file["dataset_version"]) : 1
    version == DATASET_VERSION ||
        throw(ArgumentError(_msg("D2", "$filepath is dataset version $version, GREBClimate reads $DATASET_VERSION")))
    return nothing
end

"""
Call `f(file)` on the open dataset file `filepath`, under the JLD2 lock. A missing
file is an `ArgumentError`; with `check_version` a file of another dataset version is too.
"""
function _open_dataset_file(f, filepath::AbstractString; check_version::Bool=true)
    isfile(filepath) || throw(ArgumentError(_missing_file_message(filepath)))
    return @lock _JLD2_LOCK jldopen(filepath, "r") do file
        check_version && _check_version(file, filepath)
        return f(file)
    end
end

function _read_field_entries(file)
    known = ("data", "dim_names", "coords", "ctl")
    return (
        data=file["data"],
        dim_names=file["dim_names"],
        coords=haskey(file, "coords") ? file["coords"] : nothing,
        ctl=haskey(file, "ctl") ? file["ctl"] : nothing,
        info=Dict{String,Any}(key => file[key] for key in keys(file) if key ∉ known)
    )
end

# `read_field` for the loaders: also refuses a file of another dataset version
_read_checked(filepath::AbstractString) = _open_dataset_file(_read_field_entries, filepath)

"""
    read_field(filepath::AbstractString)

Read a `.jld2` field file written by `tools/dataset/convert_greb_to_jld2.jl`.
A missing file is an `ArgumentError`.

# Returns
- named tuple `(data, dim_names, coords, ctl, info)` where:
  - `data`: Array{Float32} with shape as stored
  - `dim_names`: Vector{String} of dimension names (e.g., ["lon", "lat", "time"])
  - `coords`: `Dict{Int,Vector{Float64}}` of physical coordinate values per
    dimension index (longitude and latitude in degrees, time in days from 1
    January), or `nothing` if the file has none
  - `ctl`: raw GrADS `.ctl` metadata text, or `nothing` if the file has none
  - `info`: `Dict{String,Any}` of the other entries of the file: `description`,
    `units`, `source`, `period` and `dataset_version`
"""
read_field(filepath::AbstractString) = _open_dataset_file(_read_field_entries, filepath; check_version=false)

"""
    load_solar_forcing(jld2_dir::AbstractString, forcing_type::Symbol, index::Int=0)

Load an alternate solar-forcing table for paleo/orbital experiments.
`forcing_type` is `:paleo`, `:eccentricity`, or `:obliquity`; for the latter
two, `index` selects the matching row by coordinate value. Any other
`forcing_type`, an `index` not in the table, a table that is not `ydim x nstep_yr`
and a table with NaN or Inf are an `ArgumentError`. Used by
[`resolve`](@ref) for a [`SolarTable`](@ref) scenario; `greb_model!` swaps it
into `fields.sw_solar` for the scenario run.
"""
function load_solar_forcing(jld2_dir::AbstractString, forcing_type::Symbol, index::Int=0)
    _check_option(:forcing_type, forcing_type, _SOLAR_TABLE_KINDS)
    path = joinpath(jld2_dir, "solar_scenarios", "solar_$forcing_type.jld2")
    result = _read_checked(path)
    if forcing_type === :paleo
        table = result.data
    else
        values = Int.(result.coords[1])
        pos = findfirst(==(index), values)
        if pos === nothing
            steps = unique(diff(values))
            valid = length(steps) == 1 ? "$(first(values)) to $(last(values)) in steps of $(only(steps))" : join(values, ", ")
            throw(ArgumentError("$forcing_type index: got $index, expected $valid"))
        end
        table = result.data[pos, :, :]
    end
    # A (1, N) table would fill every latitude row of `fields.sw_solar` without an error
    size(table) == (ydim, nstep_yr) ||
        throw(ArgumentError("$path: got a $(size(table)) table, expected $((ydim, nstep_yr))"))
    _check_finite_table(table, path)
    return table
end

"""
    load_co2_scenario(jld2_dir::AbstractString, scenario::Symbol) -> Dict{Int,Float32}

Load a `year => CO2` lookup table (ppm) for an IPCC scenario (e.g. `:ssp585`,
`:rcp85`, `:rcp60`) from the combined `scenario/ipcc_scenarios.jld2`. A missing
file or table is an `ArgumentError`.

What a table holds depends on the scenario, see [`co2_scenario_label`](@ref):
the RCP tables hold an equivalent concentration, the SSP tables and `:hist`
hold CO2 only.
"""
function load_co2_scenario(jld2_dir::AbstractString, scenario::Symbol)
    table = _scenario_entry(jld2_dir, scenario, "scenarios")
    return Dict{Int,Float32}(yr => Float32(co2) for (yr, co2) in table)
end

"""
    co2_scenario_label(jld2_dir::AbstractString, scenario::Symbol) -> Symbol

What the CO2 table of `scenario` holds: `:co2` for CO2 only (the SSP tables and
`:hist`), `:co2_equivalent` for an equivalent concentration that includes the
other gases and aerosol (the RCP tables). A missing file or table is an
`ArgumentError`.
"""
function co2_scenario_label(jld2_dir::AbstractString, scenario::Symbol)
    return Symbol(_scenario_entry(jld2_dir, scenario, "labels"))
end

"""
What the combined scenario file holds for `scenario` under `entry` ("scenarios" or
"labels"), after checking the file, its version and that the scenario is in it.
"""
function _scenario_entry(jld2_dir::AbstractString, scenario::Symbol, entry::AbstractString)
    filepath = joinpath(jld2_dir, "scenario", "ipcc_scenarios.jld2")
    values = _open_dataset_file(file -> file[entry], filepath)
    haskey(values, string(scenario)) ||
        throw(ArgumentError("CO2 scenario: got :$scenario, expected $(_list(sort(collect(keys(values))))) (in $filepath)"))
    return values[string(scenario)]
end

"""
    load_co2_custom(path::AbstractString) -> Dict{Int,Float32}

Load a `year => CO2` lookup table for the `:custom_co2` experiment from a
plain-text file, one `year CO2` pair per line. Blank lines
and lines starting with `#` are skipped. A missing file, a malformed line or a
year that appears twice, or a CO2 value that is NaN, Inf or negative, is an
`ArgumentError` that names the line.
"""
function load_co2_custom(path::AbstractString)
    isfile(path) || throw(ArgumentError("custom CO2 scenario file not found: $path"))
    table = Dict{Int,Float32}()
    open(path) do io
        for (n, line) in enumerate(eachline(io))
            stripped = strip(line)
            (isempty(stripped) || startswith(stripped, "#")) && continue
            cols = split(stripped)
            year = length(cols) >= 2 ? tryparse(Int, cols[1]) : nothing
            ppm = year === nothing ? nothing : tryparse(Float32, cols[2])
            ppm === nothing &&
                throw(ArgumentError("malformed line $n in custom CO2 scenario file $path: \"$line\" (expected \"year CO2\")"))
            haskey(table, year) &&
                throw(ArgumentError("year $year appears twice in custom CO2 scenario file $path"))
            table[year] = _check_ppm("CO2 of year $year (line $n of $path)", ppm)
        end
    end
    return table
end

"""
The file of stored flux corrections in the dataset directory `dir`; normalized so
`flux_source` matches however the directory is spelled.
"""
_flux_file(dir::AbstractString) = normpath(joinpath(String(dir), "climatology", "flux_corrections.jld2"))

"""
    load_flux_corrections!(fields::ClimateFields, jld2_dir::AbstractString)

Load the flux corrections from the combined `climatology/flux_corrections.jld2`
into `fields`. A missing file or a missing table in it is an `ArgumentError`.
"""
function load_flux_corrections!(fields::ClimateFields, jld2_dir::AbstractString)
    filepath = _flux_file(jld2_dir)
    _open_dataset_file(filepath) do file
        for (field, key) in pairs(_FLUX_CORRECTION_KEYS)
            haskey(file, key) || throw(ArgumentError(_msg("D2", "$key missing in $filepath: the file is incomplete")))
            land = field === :To_flux_correction ? is_land.(fields.z_topo) : nothing
            _fill_checked!(getfield(fields, field), file[key], "$key in $filepath"; nan_ok=land)
            @info "Loaded $key"
        end
    end
    fields.flux_source = filepath
    return nothing
end

"""
    load_boundary_anomaly!(fields::ClimateFields, jld2_dir::AbstractString, source::Symbol)

Loads the anomalies of a [`BoundaryAnomaly`](@ref) scenario into `fields.boundary_anomaly`, 
a [`BoundaryAnomalyFields`](@ref).

`source` is:

- `:cmip5_rcp85`: the CMIP5 RCP8.5 ensemble mean.
- `:elnino` or `:lanina`: the ERA-Interim composite mean.

A missing file raises an `ArgumentError`. The function does not use zero as a default. 
The files belong to the optional packs `:cmip5` and `:enso`. See [`download_greb_pack`](@ref).

The first load allocates the five arrays. Until a `BoundaryAnomaly` scenario runs, `fields` 
holds none. `fields` keeps one source at a time, and it remembers that source's directory. 
For a later run with the same `fields`, directory and source, [`greb_model!`](@ref) does 
not read the files again.
"""
function load_boundary_anomaly!(fields::ClimateFields, jld2_dir::AbstractString, source::Symbol)
    files = _boundary_anomaly_files(source)
    _need_dir("BoundaryAnomaly(:$source)", jld2_dir)
    fields.boundary_anomaly_source = ("", :none)
    anomaly = something(fields.boundary_anomaly, map(_ -> zeros(Float32, xdim, ydim, nstep_yr), files))
    for (name, file) in pairs(files)
        path = joinpath(jld2_dir, "climatology", file * ".jld2")
        _fill_checked!(anomaly[name], _read_checked(path).data, path)
    end
    fields.boundary_anomaly = anomaly
    fields.boundary_anomaly_source = (String(jld2_dir), source)
    return nothing
end

"""
    load_climatology(jld2_dir::AbstractString; dataset::Symbol=:ncep, corrections::Bool=true)

Loads all GREB input data from the JLD2 files. It returns a new [`ClimateFields`](@ref).

- `dataset` selects the climatology files to read. Use `:ncep` or `:era`. Any other value 
raises an `ArgumentError`.
- `dataset` does not change `Hydrology.rain_fit`. That setting selects only the rain-regression 
coefficients. See [`Hydrology`](@ref).

These cases raise an `ArgumentError`:

- A missing file. The files for `dataset = :era` belong to the optional pack `:era`. 
See [`download_greb_pack`](@ref).
- A file with another dataset format version.

With `corrections = false`, the function skips the stored flux corrections in 
`climatology/flux_corrections.jld2`. Use this for a dataset that has none. The three correction 
arrays stay zero. A run then needs its own corrections. Use [`SpinUp`](@ref) to compute them, 
or [`NoCorrections`](@ref) to run without them.
"""
function load_climatology(jld2_dir::AbstractString; dataset::Symbol=:ncep, corrections::Bool=true)
    isdir(jld2_dir) || throw(ArgumentError(_msg("D1", "dataset directory not found: $jld2_dir")))

    fields = ClimateFields()

    _check_option(:dataset, dataset, keys(_CLIMATOLOGY_FILES))

    @info "Loading static fields"
    _load_fields!(fields, joinpath(jld2_dir, "static"), _STATIC_FILES)

    @info "Loading the $dataset climatology"
    climatology_dir = joinpath(jld2_dir, "climatology")
    _load_fields!(fields, climatology_dir, _CLIMATOLOGY_FILES[dataset])

    @info "Loading the common climatology fields"
    _load_fields!(fields, climatology_dir, _COMMON_CLIMATOLOGY_FILES)

    # Solar radiation (special: lat × time)
    @info "Loading the solar radiation table"
    solar_path = joinpath(jld2_dir, "solar", _SOLAR_FILE * ".jld2")
    solar_result = _read_checked(solar_path)
    _fill_checked!(fields.sw_solar, solar_result.data, solar_path)

    if corrections
        @info "Loading the flux corrections"
        load_flux_corrections!(fields, jld2_dir)
    end

    fields.loaded = true
    @info "Dataset loaded from $jld2_dir"
    return fields
end
