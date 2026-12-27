# Build the Retiform.jl documentation. From the project folder, run:
#
#     julia --project=docs -e 'using Pkg; Pkg.instantiate()'
#     julia --project=docs docs/make.jl
#
# and open docs/build/index.html. Add the argument `fix` to update the expected output of
# the doctests to what they produce; check the changes before committing them.
#
# On GitHub Actions, the CI workflow also publishes the documentation to GitHub Pages.

using Documenter
using Retiform

DocMeta.setdocmeta!(Retiform, :DocTestSetup, :(using Retiform); recursive=true)

makedocs(
    sitename = "Retiform.jl",
    authors = "M. Douglas Williams and other contributors",
    modules = [Retiform],
    repo = Remotes.GitHub("mdouglaswilliams", "Retiform.jl"),
    format = Documenter.HTML(
        # Plain file links work when the pages are opened from disk
        prettyurls = get(ENV, "CI", nothing) == "true",
        canonical = "https://mdouglaswilliams.github.io/Retiform.jl/stable/",
        edit_link = "main",
    ),
    pages = [
        "Home" => "index.md",
        "Background" => "background.md",
        "A Simple Inference Engine" => "simple_inference.md",
        "Tutorial" => "tutorial.md",
        "The Rule Language" => "language.md",
        "Examples" => "examples.md",
        "The Rule Network" => "network.md",
        "API Reference" => "api.md",
        "Internals" => "internals.md",
        "Internal API: Language" => "internal_api.md",
        "Internal API: Engine" => "internal_api_engine.md",
    ],
    checkdocs = :exports,
    doctest = "fix" in ARGS ? :fix : true,
)

# Publish to the gh-pages branch. This does nothing except on GitHub Actions, for a push to
# main (published as dev) or for a version tag.
deploydocs(
    repo = "github.com/mdouglaswilliams/Retiform.jl.git",
    devbranch = "main",
)
