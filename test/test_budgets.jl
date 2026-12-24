# The per-step observer of greb_model! and the budget check built on it.

function _budget_run(; steps, (setup!)=(Ts, Ta, To, q, fields) -> nothing, config=preset(:full_model))
    fields = synthetic_fields()
    r = resolve(config)
    ini = quiet(() -> init_model!(fields, r))
    fields.Ts_flux_correction .= 0.25f0
    fields.To_flux_correction .= 0.01f0
    fields.q_flux_correction .= 1.0f-7
    s = initial_state(ini)
    setup!(s.Ts, s.Ta, s.To, s.q, fields)
    check = BudgetCheck()
    state, ws, acc = ModelState(), ModelWorkspace(), MonthlyAccumulator()
    for step in 1:steps
        step!(control_time(step), ini.CO2_ctrl, s, fields, r; state, ws, acc, observer=check)
    end
    return check
end

@testset "greb_model! calls the observer before and after every step's update" begin
    calls = Tuple{GREBClimate.Phase,Symbol}[]
    its = Int[]
    times = ModelTime[]
    record = (point, view) -> (push!(calls, (view.phase, point)); push!(its, view.step); push!(times, view.time))
    # A RangeCheck rides along on the same run: with infinite limits it sees every step
    seen = RangeCheck(Ts=(-Inf, Inf), Ta=(-Inf, Inf), To=(-Inf, Inf), q=(-Inf, Inf))
    observer = (point, view) -> (record(point, view); seen(point, view))
    run_synthetic(RunSpec(ctrl=1, scnr=1), preset(:full_model; corrections=NoCorrections()); observer)
    @test seen.steps == 2N
    step = [:after_tendencies, :after_step]
    @test calls == [(phase, point) for phase in (control, scenario) for _ in 1:N for point in step]
    @test its == [it for _ in 1:2 for it in 1:N for _ in 1:2]
    # The view's time is the value the step ran at; the scenario starts in its own year
    @test first(times) === ModelTime(control, 1970, 1)
    @test last(times) === ModelTime(scenario, 1950, N)
end

@testset "the observer sees the state before the update, then after it" begin
    fields = synthetic_fields()
    r = resolve(preset(:full_model))
    ini = quiet(() -> init_model!(fields, r))
    s = initial_state(ini)
    seen = Dict{Symbol,Matrix{Float32}}()
    step!(control_time(), ini.CO2_ctrl, s, fields, r; observer=(point, view) -> (seen[point] = copy(view.Ts)))
    @test seen[:after_tendencies] == ini.surf.Ts
    @test seen[:after_step] == s.Ts
    @test s.Ts != ini.surf.Ts
end

@testset "BudgetCheck: each store changes by the sum of its flows" begin
    # A few ulp: 1e-4 K at 280 K, 1e-8 kg/kg at 0.005. A flux error of 1 W/m2
    # over the ocean moves Ts by 2e-4 K in one step.
    check = _budget_run(steps=20)
    @test check.steps == 20
    @test check.surface < 1e-4
    @test check.atmosphere < 1e-4
    @test check.ocean < 1e-4
    @test check.water < 1e-8
    @test check.floor_Ts == 0
    @test check.floor_Ta == 0
    @test check.humidity_high == 0
    @test check.rain_limit == 0
end

@testset "BudgetCheck counts the cells a limiter held" begin
    # Far enough below the floor that one step cannot lift them back over it
    cold = _budget_run(steps=1, (setup!)=function (Ts, Ta, To, q, fields)
        Ts[60, 4] = min_T_K - 0.5f0
        fields.cap_surf[60, 4] = 1.0f12
    end)
    @test (cold.floor_Ts, cold.floor_Ta) == (1, 0)
    @test cold.surface < 1e-4          # the floor is part of the expected value
    cold = _budget_run(steps=1, (setup!)=(Ts, Ta, To, q, fields) -> (Ta[5, 6] = -5000.0f0))
    @test (cold.floor_Ts, cold.floor_Ta) == (0, 1)

    wet = _budget_run(steps=1,
        (setup!)=(Ts, Ta, To, q, fields) -> (fields.q_flux_correction[7, 8, 1]=0.5f0; fields.q_flux_correction[9, 10, 1]=-0.5f0))
    # The fixture's coldest row rains out more than it holds on its own
    base = _budget_run(steps=1)
    @test wet.humidity_high == base.humidity_high + 1
    @test wet.humidity_low == base.humidity_low + 1
    @test wet.water < 1e-8

    limited = _budget_run(steps=1, config=preset(:full_model; hydrology=Hydrology(rain=:rh)),
        (setup!)=(Ts, Ta, To, q, fields) -> (fields.rain_limit .= -1.0f0))
    @test limited.rain_limit == X * Y
end

@testset "RangeCheck: the first step outside the physical range is recorded" begin
    step_view(step; Ts=280, Ta=270, To=285, q=0.005) = (; phase=control, step, year=1950, Ts=field(Ts), Ta=field(Ta), To=field(To), q=field(q))

    check = RangeCheck()
    check(:after_tendencies, step_view(1; Ts=1e24))     # only the state after the step is checked
    @test check.steps == 0 && in_range(check)
    check(:after_step, step_view(1))
    check(:after_step, step_view(2; Ta=265))
    @test check.steps == 2 && in_range(check)
    @test check.seen.Ta == (265.0f0, 270.0f0) && check.seen.Ts == (280.0f0, 280.0f0)

    # A cell that ran away, then a later one: the first is kept
    runaway = step_view(3)
    runaway.Ts[5, 7] = 1.0f24
    check(:after_step, runaway)
    check(:after_step, step_view(4; q=-1))
    @test !in_range(check)
    @test check.first == (phase=control, step=3, year=1950, field=:Ts, value=1.0f24)
    @test check.seen.q[1] == -1.0f0

    # A NaN is outside; limits can be set
    nan = RangeCheck()
    nan(:after_step, step_view(1; To=NaN))
    @test !in_range(nan) && nan.first.field === :To
    @test nan.seen.To == (Inf32, -Inf32)    # the extremes skip NaN
    mixed = step_view(1)
    mixed.To[3, 5], mixed.To[4, 5] = NaN32, 290.0f0
    nan(:after_step, mixed)
    @test nan.seen.To == (285.0f0, 290.0f0)
    narrow = RangeCheck(Ts=(285, 300))
    narrow(:after_step, step_view(1))
    @test narrow.first.field === :Ts && narrow.first.value == 280.0f0
    # Its use in a run, over the control and the scenario, is in the observer testset above
end
