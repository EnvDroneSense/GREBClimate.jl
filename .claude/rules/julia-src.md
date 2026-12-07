---
paths: ["src/**/*.jl"]
---

**Hot path.** `circulation!` is about 94% of the cost of a timestep. It outweighs everything else in `src/`.

- Longitude buffers have `nghost` periodic ghost cells at each end (`core/constants.jl`). `nghost` equals the stencil reach: widen both together.
- After a change to a hot loop, check `code_native` of `_diffusion!` and `_advection!`: no `gather`, and no `cvtss2sd`/`cvtsd2ss` (a stray `Float64`).
- Changes to `circulation!` must be bit-identical. A deviation needs a measured reason and the user's approval.
- Optimization gains do not add up. Measure the combination.
- `@inbounds` is deliberate. Do not add or remove it casually.
- Use generic indexing (`axes`, `eachindex`); do not assume `1:n`.

**Constant names.** Physical scalars and grid sizes are lower case and keep their Fortran names (`grav`, `cp_air`, `xdim`, `nstep_yr`), also when exported. Tables, file lists, switches and data-release values are upper case (`_OVERRIDES`, `DATA_PACKS`). Do not rename one group to match the other.
