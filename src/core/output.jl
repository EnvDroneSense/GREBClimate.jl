# How the annual summary line names the year: the spin-up counts its years from 1
_year_label(t::ModelTime) = t.phase === spinup ? "spin-up year $(year(t) - t.start_year + 1)" : string(year(t))

# The two cells of the annual summary line: label, longitude index, latitude index
function _sample_cell(lon, lat)
    i = argmin(abs.(lon_grid .- lon))
    j = argmin(abs.(lat_grid .- lat))
    return ("$lon E $lat N", i, j)
end
const _SAMPLE_CELLS = (_sample_cell(178, 9), _sample_cell(58, 51))

"""
    diagnostics!(t::ModelTime, surf::SurfaceState, state)

Add the current timestep to the annual-mean buffers in `state`.

At the last timestep of the year:

1. Average the buffers.
2. Log the annual summary with `@info`. The summary: area-weighted global mean + two sample cells (°C)
3. Reset the buffers for the next year.
"""
function diagnostics!(t::ModelTime, surf::SurfaceState, state::ModelState)
    # Accumulate
    Ts_annual_mean = state.Ts_annual_mean
    Ts = surf.Ts

    @turbo for j in 1:ydim
        for i in 1:xdim
            Ts_annual_mean[i, j] += Ts[i, j]
        end
    end

    if is_year_end(t)
        # Compute annual means
        n = nstep_yr
        state.Ts_annual_mean ./= n

        # Annual-mean surface temperature (°C): global mean and the two sample cells
        celsius(T) = round(T - 273.15; digits=2)
        cells = join(("$label $(celsius(state.Ts_annual_mean[i, j]))" for (label, i, j) in _SAMPLE_CELLS), "; ")
        mean_Ts = global_mean(state.Ts_annual_mean)
        # A diverged run would otherwise go on to the end and return NaN
        state.strict && !isfinite(mean_Ts) &&
            error(_msg("R2", "run diverged in $(_year_label(t)): global mean Ts is $mean_Ts"))
        @info "$(_year_label(t)): Ts global mean $(celsius(mean_Ts)) °C; $cells"

        # Reset accumulators
        fill!(state.Ts_annual_mean, 0.0f0)
    end
    return nothing
end

"""
    output!(t::ModelTime, surf::SurfaceState, tend, ws, output_buf, times, acc)

Accumulate the current timestep into `acc`. On the last timestep of a month,
push the monthly-mean [`MonthlyRecord`](@ref) onto `output_buf` + its
[`RecordTime`](@ref) onto `times`. Then reset `acc`. 

`tend` is the `NamedTuple` [`tendencies!`](@ref) returns; `ws.precip`/`evap`/
`qcrcl` hold this step's converted precipitation, evaporation, moisture-circulation output.
"""
function output!(t::ModelTime, surf::SurfaceState, tend, ws::ModelWorkspace,
        output_buf::Vector{MonthlyRecord}, times::Vector{RecordTime}, acc::MonthlyAccumulator)
    accumulate!(acc, surf, tend, ws)

    if is_month_end(t)
        push!(output_buf, monthly_means(acc, steps_in_month(month(t))))
        push!(times, (year=year(t), month=month(t)))
        reset!(acc)
    end
    return nothing
end

"""
    time_loop!(t::ModelTime, CO2, Ts, Ta, To, q, output_buf, times, fields, state, ws, acc, r::ResolvedConfig;
               ws_a=ws, ws_q=ws, observer=nothing)

One full model timestep at time `t`:

1. Compute the tendencies with [`tendencies!`](@ref).
2. Integrate `Ts`, `Ta`, `To` and `q` forward. Apply the flux corrections.
3. Run [`seaice!`](@ref).
4. Call [`output!`](@ref) and [`diagnostics!`](@ref).

`observer` is called before and after the update. (See [`greb_model!`](@ref))
"""
function time_loop!(t::ModelTime, CO2, Ts, Ta, To, q, output_buf, times,
        fields::ClimateFields, state::ModelState, ws::ModelWorkspace, acc::MonthlyAccumulator,
        r::ResolvedConfig; ws_a::ModelWorkspace=ws, ws_q::ModelWorkspace=ws,
        observer=nothing)
    slice = data_slice(t)

    # Compute tendencies
    tend = tendencies!(CO2, Ts, Ta, To, q, fields, state, ws, slice, r; ws_a=ws_a, ws_q=ws_q)

    observer === nothing ||
        observer(:after_tendencies, _step_view(t, CO2, Ts, Ta, To, q, tend, fields, r))

    # Correction views
    TF_corr = clim_slice(fields.Ts_flux_correction, slice)
    qF_corr = clim_slice(fields.q_flux_correction, slice)
    ToF_corr = clim_slice(fields.To_flux_correction, slice)
    cap_surf = fields.cap_surf
    wz_vapor = fields.wz_vapor

    hydro_on = r.config.processes.hydrology !== :none ? 1.0f0 : 0.0f0

    SW = tend.SW
    LW_surf = tend.LW_surf
    LW_down = tend.LW_down
    Q_lat = tend.Q_lat
    Q_sens = tend.Q_sens
    dTa_crcl = tend.dTa_crcl
    LW_up = tend.LW_up
    em = tend.em
    Q_lat_air = tend.Q_lat_air
    dTo = tend.dTo
    dT_ocean = tend.dT_ocean
    dq_eva = tend.dq_eva
    dq_rain = tend.dq_rain
    dq_crcl = tend.dq_crcl
    precip = ws.precip
    evap = ws.evap
    qcrcl = ws.qcrcl

    # Surface/air temperature, deep ocean, and humidity update
    @turbo for j in 1:ydim
        for i in 1:xdim
            Ts[i, j] = Ts[i, j] + dT_ocean[i, j] + Δt * (@surface_flux(i, j) + TF_corr[i, j]) / cap_surf[i, j]
            Ta[i, j] = Ta[i, j] + dTa_crcl[i, j] + Δt * @atmosphere_flux(i, j) / cap_air

            Ts[i, j] = ifelse(Ts[i, j] < min_T_K, min_T_K, Ts[i, j])
            Ta[i, j] = ifelse(Ta[i, j] < min_T_K, min_T_K, Ta[i, j])

            To[i, j] = To[i, j] + dTo[i, j] + ToF_corr[i, j]

            tb = Δt * (dq_eva[i, j] + dq_rain[i, j]) + dq_crcl[i, j] + qF_corr[i, j]
            tb = ifelse(tb <= -q[i, j], -min_humidity_change * q[i, j], tb)
            tb = ifelse(tb > max_humidity_change, max_humidity_change, tb)
            tb = hydro_on * tb
            q[i, j] = q[i, j] + tb

            precip[i, j] = (-dq_rain[i, j]) * wz_vapor[i, j] * q_to_mm_per_day
            evap[i, j] = dq_eva[i, j] * wz_vapor[i, j] * q_to_mm_per_day
            qcrcl[i, j] = dq_crcl[i, j]
        end
    end

    # Sea ice heat capacity
    seaice!(fields, Ts, slice, r.config.processes)

    observer === nothing ||
        observer(:after_step, _step_view(t, CO2, Ts, Ta, To, q, tend, fields, r))

    # Output and diagnostics
    surf = SurfaceState(Ts, Ta, To, q)
    output!(t, surf, tend, ws, output_buf, times, acc)
    diagnostics!(t, surf, state)

    return nothing
end
