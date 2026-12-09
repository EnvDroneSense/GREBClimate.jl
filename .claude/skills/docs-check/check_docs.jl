# Static docs checks: local Markdown links resolve and Julia version claims agree.
# Stdlib only and does not load the package. Snippets are not run here (see SKILL.md).
#
#   julia .claude/skills/docs-check/check_docs.jl

using TOML

const ROOT = normpath(@__DIR__, "..", "..", "..")
# Other environments, build output, local data and worktrees.
const SKIP_DIRS = (".git", ".julia", ".claude/worktrees", "viz", "docs/build",
    "dataset_packs", "greb_input_data", "Data", "benchmark/profiles", "node_modules")

relative(path) = replace(relpath(path, ROOT), '\\' => '/')

function markdown_files()
    files = String[]
    for (dir, dirs, names) in walkdir(ROOT)
        filter!(d -> relative(joinpath(dir, d)) ∉ SKIP_DIRS, dirs)
        append!(files, (joinpath(dir, n) for n in names if endswith(n, ".md")))
    end
    return files
end

# Only inline `[text](target)` links; URLs, anchors and Documenter @ref are skipped.
function check_links()
    failures, checked, files = String[], 0, markdown_files()
    for path in files, m in eachmatch(r"\[[^\]]*\]\(([^)\s]+)\)", read(path, String))
        target = m[1]
        startswith(target, r"http|mailto:|#|@ref") && continue
        checked += 1
        file = first(split(target, '#'))
        ispath(joinpath(dirname(path), file)) ||
            push!(failures, "$(relative(path)) -> $target (does not exist)")
    end
    println("  $checked local links in $(length(files)) files checked")
    return failures
end

function check_versions()
    compat = get(TOML.parsefile(joinpath(ROOT, "Project.toml"))["compat"], "julia", nothing)
    compat === nothing && return ["Project.toml has no julia compat bound"]
    claims = ["Project.toml" => compat]
    for file in ("README.md", "docs/src/index.md")
        text = read(joinpath(ROOT, file), String)
        append!(claims, (file => m[1] for m in eachmatch(r"Julia\s+\*{0,2}(1\.\d+)"i, text)))
    end
    all(c -> c.second == compat, claims) || return ["disagreement: " * join(unique(claims), "; ")]
    println("  all sources say Julia $compat")
    return String[]
end

# Every `_msg("D1", ...)` code in src/ has an entry on the troubleshooting page, and the reverse.
function check_error_codes()
    used = Set{String}()
    for (dir, _, names) in walkdir(joinpath(ROOT, "src")), n in names
        endswith(n, ".jl") &&
            union!(used, (m[1] for m in eachmatch(r"_msg\(\"([A-Z]\d+)\"", read(joinpath(dir, n), String))))
    end
    page = read(joinpath(ROOT, "docs", "src", "troubleshooting.md"), String)
    documented = Set(m[1] for m in eachmatch(r"(?m)^## ([A-Z]\d+) ", page))
    println("  $(length(used)) error codes in src/, $(length(documented)) on the page")
    return vcat(["code $c has no entry in docs/src/troubleshooting.md" for c in sort!(collect(setdiff(used, documented)))],
        ["entry $c in docs/src/troubleshooting.md is not used in src/" for c in sort!(collect(setdiff(documented, used)))])
end

failures = String[]
for (title, check) in ("local markdown links resolve" => check_links,
    "Julia version claims agree" => check_versions,
    "error codes match the troubleshooting page" => check_error_codes)
    println("\n", title)
    found = check()
    foreach(f -> println("  FAIL  ", f), found)
    append!(failures, found)
end

if isempty(failures)
    println("\ndocs-check: all static checks passed.")
    println("STILL REQUIRED: run the documented snippets. See SKILL.md (Running the snippets).")
else
    println("\ndocs-check: $(length(failures)) failure(s).")
    exit(1)
end
