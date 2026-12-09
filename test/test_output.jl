# Per-timestep bookkeeping: diagnostics!, output!, time_loop!, climatology helpers.

@testset "monthly_climatology/scenario_anomalies" begin
    # Records with every field filled to one scalar value make the averaging
    # arithmetic trivial to check by hand.
    @test monthly_climatology(MonthlyRecord[]) == MonthlyRecord[]

    # Final-year-only.
    two_years = MonthlyRecord[uniform_record(Float64(idx)) for idx in 1:24]
    clim = monthly_climatology(two_years)
    @test length(clim) == 12
    for m in 1:12
        @test all(==(Float64(m + 12)), clim[m].Ts)
    end

    # Non-12-multiple count: only 5 records -> months 6..12 never occur
    # and must fall back to records[1] exactly (not e.g. NaN/zero).
    five = MonthlyRecord[uniform_record(Float64(idx)) for idx in 1:5]
    clim5 = monthly_climatology(five)
    for m in 1:5
        @test all(==(Float64(m)), clim5[m].Ts)
    end
    for m in 6:12
        @test clim5[m] == five[1]
    end

    ctrl_clim = MonthlyRecord[uniform_record(100.0 + m) for m in 1:12]
    scnr = MonthlyRecord[uniform_record(Float64(idx)) for idx in 1:24]
    times = record_times(1950, 24)
    anom = scenario_anomalies(scnr, times, ctrl_clim)
    @test all(==(1.0 - 101.0), anom[1].Ts)
    @test all(==(13.0 - 101.0), anom[13].Ts)
    @test all(==(12.0 - 112.0), anom[12].Ts)

    # Early-return guards: empty scnr_records or empty ctrl_clim ->
    # scnr_records passed straight through, not turned into anomalies.
    @test scenario_anomalies(MonthlyRecord[], RecordTime[], ctrl_clim) == MonthlyRecord[]
    @test scenario_anomalies(scnr, times, MonthlyRecord[]) == scnr

    # The control month comes from the record's time, not from its position
    july = scenario_anomalies(scnr[1:1], [(year=1950, month=7)], ctrl_clim)
    @test all(==(1.0 - 107.0), july[1].Ts)
end

@testset "ice_climatology" begin
    # Same record-index-encodes-value trick as the climatology test
    # above: final-year-only.
    ice_record(v) = uniform_record(0; ice=v)

    @test all(iszero, ice_climatology(MonthlyRecord[]))

    two_years = MonthlyRecord[ice_record(Float64(idx)) for idx in 1:24]
    clim = ice_climatology(two_years)
    @test size(clim) == (X, Y, 12)
    for m in 1:12
        @test all(==(Float64(m + 12)), clim[:, :, m])
    end
end

@testset "diagnostics! accumulates annual means and resets at year end" begin
    state = ModelState()
    surf = SurfaceState(field(280), field(270), field(285), field(0.005))

    diagnostics!(control_time(1), surf, state)
    @test all(==(280.0), state.Ts_annual_mean)   # accumulated once, no averaging/reset yet

    # Logs the annual summary line. Two steps of 280 K over a year of 730: 0.77 K,
    # the same in the global mean and in the two cells
    @test_logs (:info, "1970: Ts global mean -272.38 °C; 178 E 9 N -272.38; 58 E 51 N -272.38") diagnostics!(
        control_time(N), surf, state)
    @test all(iszero, state.Ts_annual_mean)      # reset after year end

    # The spin-up counts its years from 1; the other phases show the calendar year
    spinup_end = ModelTime(spinup, 1970, 2 * N)
    @test GREBClimate._year_label(spinup_end) == "spin-up year 2"
    @test GREBClimate._year_label(scenario_time(1950, N + 1)) == "1951"
end

@testset "diagnostics! stops a diverged run unless the state is not strict" begin
    nan_surf = SurfaceState(field(NaN), field(270), field(285), field(0.005))
    @test_throws "[R2] run diverged in 1970" diagnostics!(control_time(N), nan_surf, ModelState())
    @test_logs (:info, r"1970: Ts global mean NaN") diagnostics!(control_time(N), nan_surf, ModelState(strict=false))
end

@testset "output! pushes a monthly-mean MonthlyRecord at month boundaries" begin
    ws = ModelWorkspace()
    acc = MonthlyAccumulator()
    surf = SurfaceState(field(280), field(270), field(285), field(0.005))
    tend = (albedo=field(0.3), SW=field(100), ice_cover=field(0.1), LW_surf=field(-50),
        Q_lat=field(-20), Q_sens=field(-5), LW_up=field(-200), LW_down=field(-210), em=field(0.75))
    ws.precip .= 2.0
    ws.evap .= 1.0
    ws.qcrcl .= 0.5

    output_buf = MonthlyRecord[]
    times = RecordTime[]
    for step in 1:steps_in_month(1)
        output!(scenario_time(1950, step), surf, tend, ws, output_buf, times, acc)
    end

    @test length(output_buf) == 1
    @test times == [(year=1950, month=1)]
    @test all(==(280.0), output_buf[1].Ts)
    @test all(==(2.0), output_buf[1].precip)
    # Out to space: what the air emits upward plus the part of the surface's
    # emission the air lets through, 200 + (1 - 0.75) * 50. Positive upward.
    @test all(==(212.5), output_buf[1].olr)
    @test all(==(210.0), output_buf[1].lwdown)   # positive into the surface

    # Every field of the list reaches the record under its own name
    @test keys(output_buf[1]) == OUTPUT_FIELDS
    expected = (Ts=280.0, Ta=270.0, To=285.0, q=0.005, albedo=0.3, ice=0.1, precip=2.0, evap=1.0,
        qcrcl=0.5, sw=100.0, lw=-50.0, qlat=-20.0, qsens=-5.0, olr=212.5, lwdown=210.0)
    for name in OUTPUT_FIELDS
        @test all(x -> isapprox(x, expected[name]; rtol=1.0f-5), output_buf[1][name])
    end
    @test all(f -> all(iszero, getfield(acc, f)), fieldnames(MonthlyAccumulator))   # reset after the record
end

# All ocean, with wind and rising air
_time_loop_fields() = constant_fields(z_topo=-1.0, swet=0.5, u=2.0, v=1.0, omega=0.001, omega_std=0.01, wind_speed=4.0)

@testset "time_loop! integrates one timestep and clamps at min_T_K" begin
    fields = _time_loop_fields()
    cfg = resolve(preset(:full_model))
    ini = init_model!(fields, cfg)
    # A heat capacity so large that one step cannot lift Ts back over the floor
    fields.cap_surf .= 1.0f12
    s = (; initial_state(ini)..., Ts=fill(min_T_K - 0.5, X, Y))
    q_before = s.q[9, 10]
    fields.q_flux_correction[9, 10, 1] = -0.5f0     # takes more humidity than the cell holds
    out = step!(control_time(), ini.CO2_ctrl, s, fields, cfg)
    @test s.q[9, 10] ≈ 0.1f0 * q_before     # the limiter leaves a tenth

    @test all(isfinite, s.Ts)
    @test all(isfinite, s.Ta)
    @test all(isfinite, s.To)
    @test all(isfinite, s.q)
    @test all(>=(min_T_K), s.Ts)
    @test all(>=(min_T_K), s.Ta)
    @test isempty(out.records) && isempty(out.times)

    # Air so hot that one step of emission overshoots below the floor
    fields = _time_loop_fields()
    ini = init_model!(fields, cfg)
    s = (; initial_state(ini)..., Ta=fill(3000.0f0, X, Y))
    step!(control_time(), ini.CO2_ctrl, s, fields, cfg)
    @test all(==(min_T_K), s.Ta)
end

@testset "time_loop! writes the step's precipitation, evaporation and moisture circulation to ws" begin
    fields = _time_loop_fields()
    cfg = resolve(preset(:full_model))
    ini = init_model!(fields, cfg)
    s = initial_state(ini)
    ws = ModelWorkspace()
    seen = Ref{Any}(nothing)
    step!(control_time(), ini.CO2_ctrl, s, fields, cfg; ws, observer=(point, view) -> point === :after_step && (seen[] = (dq_eva=copy(view.tend.dq_eva), dq_rain=copy(view.tend.dq_rain),
        dq_crcl=copy(view.tend.dq_crcl))))
    tend = seen[]
    @test ws.qcrcl == tend.dq_crcl
    @test ws.evap == tend.dq_eva .* fields.wz_vapor .* q_to_mm_per_day
    @test ws.precip == -tend.dq_rain .* fields.wz_vapor .* q_to_mm_per_day
    @test any(!=(0.0f0), ws.qcrcl) && any(!=(0.0f0), ws.evap)
end

@testset "time_loop!'s min_T_K floor leaves NaN as NaN" begin
    # A max-based floor inside @turbo turns NaN into min_T_K, which hides a
    # failed run behind a plausible-looking cold planet.
    fields = _time_loop_fields()
    cfg = resolve(preset(:full_model))
    ini = init_model!(fields, cfg)
    s = initial_state(ini)
    s.Ts[5, 5] = NaN32
    s.Ta[40, 30] = NaN32
    step!(control_time(), ini.CO2_ctrl, s, fields, cfg)

    @test isnan(s.Ts[5, 5])
    @test isnan(s.Ta[40, 30])
end

@testset "lat_grid and lon_grid hold the cell centres" begin
    @test length(lat_grid) == ydim && length(lon_grid) == xdim
    @test (first(lat_grid), last(lat_grid)) == (-88.125f0, 88.125f0)
    @test (first(lon_grid), last(lon_grid)) == (1.875f0, 358.125f0)
    @test issorted(lat_grid; lt=<=) && issorted(lon_grid; lt=<=)
end

@testset "global_mean weights each row by the cosine of its latitude" begin
    @test global_mean(fill(3.5f0, X, Y)) ≈ 3.5
    # A field equal to the latitude weight: mean of cos^2 over mean of cos
    w = cosd.(lat_grid)
    field = repeat(w', X, 1)
    @test global_mean(field) ≈ sum(abs2, w) / sum(w) rtol = 1e-6
    # The poles count less than in a plain mean
    polar = zeros(Float32, X, Y)
    polar[:, 1] .= 1
    polar[:, Y] .= 1
    @test global_mean(polar) < sum(polar) / length(polar) / 10
    @test_throws DimensionMismatch global_mean(zeros(Y, X))
    # The sample cells of the annual line are where their labels say
    for (label, i, j) in GREBClimate._SAMPLE_CELLS
        lon, lat = (i - 0.5) * dlon, lat_grid[j]
        @test label == "$(round(Int, lon)) E $(round(Int, lat)) N"
    end
end
