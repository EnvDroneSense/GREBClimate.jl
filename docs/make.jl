# =============================================================================
# docs/make.jl - builds the GREBClimate.jl Documenter site.
#
# Local build (once, to link the docs env to the local package source):
#   julia --project=docs -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'
#   julia --project=docs docs/make.jl
#
# CI (see .github/workflows/docs.yml) uses julia-actions/julia-docdeploy@v1,
# which runs the equivalent `Pkg.develop` step automatically before this file.
# =============================================================================

using Documenter
using GREBClimate

# `jldoctest` blocks run in a fresh session, so each needs the package in scope.
# makedocs executes them and fails the build on a mismatch.
DocMeta.setdocmeta!(GREBClimate, :DocTestSetup, :(using GREBClimate); recursive = true)

makedocs(
    sitename = "GREBClimate.jl",
    modules = [GREBClimate],
    authors = "Thomas Struys",
    checkdocs = :exports,
    pages = [
        "Home" => "index.md",
        "Tutorial" => [
            "Steps of a run" => "tutorial.md",
            "Examples" => "examples.md",
            "Ensembles (experimental)" => "ensemble.md",
        ],
        "Input data" => "data.md",
        "Model overview" => "model.md",
        "Time and calendar" => "time.md",
        "Plots and notebook" => [
            "Overview" => "viz/index.md",
            "Plots" => "viz/plots.md",
            "Building blocks" => "viz/tools.md",
            "Interpretation" => "viz/interpreting.md",
        ],
        "Configuration" => "configuration.md",
        "Troubleshooting" => "troubleshooting.md",
        "Developer tools" => [
            "Overview" => "dev/index.md",
            "Dataset tools" => "dev/dataset_tools.md",
            "Benchmarks" => "dev/benchmarks.md",
            "Profiling" => "dev/profiling.md",
            "Fortran comparison" => "dev/fortran.md",
            "Diagnostics" => "dev/diagnostics.md",
            "Validation" => "dev/validation.md",
            "Testing" => "dev/testing.md",
            "Code conventions" => "dev/conventions.md",
        ],
        "API Reference" => "api.md",
    ],
)

deploydocs(
    repo = "github.com/EnvDroneSense/GREBClimate.jl.git",
    devbranch = "main",
)
