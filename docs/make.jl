# Build the Rules.jl documentation. From the project folder, run:
#
#     julia --project=docs -e 'using Pkg; Pkg.instantiate()'
#     julia --project=docs docs/make.jl
#
# and open docs/build/index.html. Add the argument `fix` to update the expected output of
# the doctests to what they produce; check the changes before committing them.

using Documenter
using Rules

DocMeta.setdocmeta!(Rules, :DocTestSetup, :(using Rules); recursive=true)

makedocs(
    sitename = "Rules.jl",
    authors = "M. Douglas Williams and other contributors",
    modules = [Rules],
    format = Documenter.HTML(
        # Plain file links work when the pages are opened from disk
        prettyurls = get(ENV, "CI", nothing) == "true",
        edit_link = nothing,
        repolink = nothing,
    ),
    # The repository has no remote yet, so the pages have no links to their source
    remotes = nothing,
    pages = [
        "Home" => "index.md",
        "Tutorial" => "tutorial.md",
        "The Rule Language" => "language.md",
        "Examples" => "examples.md",
        "API Reference" => "api.md",
        "Internals" => "internals.md",
    ],
    checkdocs = :exports,
    doctest = "fix" in ARGS ? :fix : true,
)
