# Retiform.jl

[![CI](https://github.com/mdouglaswilliams/Retiform.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/mdouglaswilliams/Retiform.jl/actions/workflows/CI.yml)
[![Coverage](https://codecov.io/gh/mdouglaswilliams/Retiform.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/mdouglaswilliams/Retiform.jl)
[![Docs: stable](https://img.shields.io/badge/docs-stable-blue.svg)](https://mdouglaswilliams.github.io/Retiform.jl/stable/)
[![Docs: dev](https://img.shields.io/badge/docs-dev-blue.svg)](https://mdouglaswilliams.github.io/Retiform.jl/dev/)
[![Version](https://img.shields.io/github/v/tag/mdouglaswilliams/Retiform.jl?label=version&sort=semver)](https://github.com/mdouglaswilliams/Retiform.jl/tags)
[![Julia 1.10+](https://img.shields.io/badge/julia-1.10%2B-9558B2.svg)](https://julialang.org)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE.md)

A hybrid forward and backward chaining rule-based inference engine and language in Julia.

You describe a problem as **facts** and **rules**. A rule's preconditions are patterns
that match facts, and its action is ordinary Julia code that can add, remove, or replace
facts. The engine finds every combination of facts that satisfies a rule, and runs the
rules one at a time until no more can run.

## Status

Version 0.4.0, in early development. The API may change.

- **Works:** forward chaining. This includes rules with variables and constraints, facts
  and patterns with named fields and templates, the `no` and `all` existential patterns,
  retraction, rule priorities, six agenda strategies, tracing, and graphing the rule
  network.
- **Not yet implemented:** backward chaining.

## Installation

Install it from the General registry, in the Julia REPL:

```julia
using Pkg
Pkg.add("Retiform")
```

or type `]` and run `add Retiform`. To try the latest development version instead:

```julia
Pkg.add(url="https://github.com/mdouglaswilliams/Retiform.jl")
```

It needs Julia 1.10 or later. It's tested on Julia 1.13.

## Example

```julia
using Retiform

rules = Ruleset()

@rule (double, rules) begin
    number(_x)
    =>
    @posit doubled(_x, $(2 * _x))
end

@facts (numbers, rules) begin
    number(1)
    number(2)
end

@inference begin
    activate(rules)
    start_inference()
    wm()
end
```

This prints the working memory at the end:

```
Working Memory: 4 entries
  f-1: number(1)
  f-2: number(2)
  f-3: doubled(2, 4)
  f-4: doubled(1, 2)
```

## Documentation

The [documentation](https://mdouglaswilliams.github.io/Retiform.jl/stable/) has a
tutorial, a reference for the rule language, a walk-through of the examples, the API
reference, and notes on how the engine works. It describes the latest release; the
[development version](https://mdouglaswilliams.github.io/Retiform.jl/dev/) describes the
`main` branch. It is built with
[Documenter.jl](https://documenter.juliadocs.org). To build it yourself, run this from this
folder:

```
julia --project=docs -e 'using Pkg; Pkg.instantiate()'
julia --project=docs docs/make.jl
```

Then open `docs/build/index.html`. The build also runs the examples in the documentation
and checks their output.

## Examples

The [examples](examples) folder has five complete programs that use Retiform, and
`simple_inference.jl`, a proof of concept of forward chaining that doesn't. Run each one
from this folder:

| Example | What it shows | Command |
|---------|---------------|---------|
| [Ancestors.jl](examples/Ancestors.jl) | Finds a person's ancestors in a family tree. It asks for a name; try `penelope`. | `julia --project=. examples/Ancestors.jl` |
| [AncestorsFields.jl](examples/AncestorsFields.jl) | The same search with named fields, templates, and `_parents[:mother]` to read a field. | `julia --project=. examples/AncestorsFields.jl` |
| [Towers.jl](examples/Towers.jl) | Solves the Towers of Hanoi for 6 rings in 63 moves, using goals and `no`/`all` patterns. Writes `towers.dot`. | `julia --project=. examples/Towers.jl` |
| [ReactorFields.jl](examples/ReactorFields.jl) | A translation of an OPS5 program that diagnoses nuclear reactor accidents, using fields, templates, `@modify`, and priorities in place of OPS5's LEX strategy. It asks for readings and questions. | `julia --project=. examples/ReactorFields.jl` |
| [Fizzbuzz.jl](examples/Fizzbuzz.jl) | Counts to 100 with a two-step rule cycle, using the `:complexity` strategy to pick FIZZBUZZ over FIZZ or BUZZ. | `julia --project=. examples/Fizzbuzz.jl` |
| [simple_inference.jl](examples/simple_inference.jl) | A forward-chaining engine in about 230 lines, without Retiform, running the same ancestors search. An empty name ends it. | `julia examples/simple_inference.jl` |

## Known limitations

- Backward chaining is not implemented. Activating a ruleset with a backward rule throws
  an `ArgumentError`.
- `no` and `all` are the only existentials.

## Development

Run the tests from this folder:

```
julia --project=. -e 'using Pkg; Pkg.test()'
```

There are 702 tests. They cover every source file, the engine running complete rulesets,
and the output of all five examples. A consistency check also makes 500 runs of random
assertions and retractions, and compares the result with an inference built from scratch.

On GitHub, the [CI workflow](.github/workflows/CI.yml) runs the tests on every push and
pull request: on Julia 1.10 and the latest release on Linux, and on the latest release on
Windows. It also builds the documentation, which runs its doctests, and for a push to
`main` publishes it to GitHub Pages.

## License

MIT, by M. Douglas Williams and [other contributors](Contributors.txt). See
[LICENSE.md](LICENSE.md).
