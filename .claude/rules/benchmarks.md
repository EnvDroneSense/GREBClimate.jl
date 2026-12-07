---
paths: ["benchmark/**/*.jl"]
---

`benchmark/README.md` documents the modes, the noise rules and the profiler. Rules for edits here:

- Chairmarks lives only in `benchmark/Project.toml`. `tools/ToolBox.jl` must stay free of it.
- The `driver` mode of the Fortran script loads the package only, so its Julia time has no benchmark packages in it.
- A speed-up is shown only with `compare` or `ab`. Wall-clock times from different sessions are not comparable.
- Never record test-suite wall-clock times as benchmark results.
