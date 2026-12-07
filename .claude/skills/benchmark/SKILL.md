---
name: benchmark
description: Use when asked to benchmark, time or profile GREBClimate.jl, to check whether a change is faster, to compare thread counts, or to compare with the Fortran GREB.
---

# GREB benchmark

Read `benchmark/README.md` first. It has the set-up line, modes, flags, noise rules, counters and report files. Do not guess a flag.

Run from the repository root:

| Question | Command |
|---|---|
| How fast is a run | `julia --project=benchmark -t 2,0 benchmark/run.jl time` |
| Is this commit faster than an older one | `... -t 2,0 benchmark/run.jl ab --base=REV` |
| Is kernel B faster than A | `... -t 2,0 benchmark/run.jl compare --only=A,B` |
| Where does the time go in one step | `... -t 2,0 benchmark/run.jl kernels` |
| Speedup per thread count | `... -t 2,0 benchmark/run.jl threads` |
| Where does a whole run spend its time | `... -t 1 benchmark/run.jl profile` |
| Allocations, runtime dispatch, change between two profiles | `allocs`, `dispatch`, `diff <before> <after>` |
| Same result as the Fortran | `julia --project=benchmark benchmark/fortran/run_fortran_comparison.jl verify` |
| Time against the Fortran | `... run_fortran_comparison.jl compare` |

## Report

- Do not quote a run marked NOISY or a run with a failed self-check. Check the power source it prints.
- Claim a speed-up only from `compare` or `ab`. A profile share is the limit of a gain, not a gain.
- Run `threads` several times. Compare speedups, not absolute times.
- Quote profile shares with the commit and the sample count.
- The Fortran comparison needs gfortran and the Fortran source (`GREB_GFORTRAN`, `GREB_FORTRAN_DIR`). The Julia time in it includes start-up and compilation.
- Say when noise makes a reading unusable.

## Checks that go with a timing change

| Check | When |
|---|---|
| `test/test_golden.jl` or a diff against a saved run | Always: a faster wrong answer is not a gain |
| `test/test_threading.jl` with `-t 2,0` | The parallel `circulation!` branch changed; the default `Pkg.test()` has one thread |
| `InteractiveUtils.code_native`: look for `gather`, `cvtss2sd`, `cvtsd2ss` | A `@turbo` loop changed |
