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
facts. The engine compiles the rules into a Rete network, which finds every combination of
facts that satisfies a rule. It puts each one on an agenda, and runs them one at a time
until no more can run.

Retiform is a reimplementation in Julia of the
[Racket Inference Collection](https://planet.racket-lang.org/package-source/williams/inference.plt/2/1/planet-docs/inference/index.html).
Julia suits it because macros let it provide the rule language, and its data structures
make an efficient rule network.

## Status

Version 0.5.0, in early development. The API may change.

- **Works:** forward and backward chaining. This includes rules with variables and
  constraints, backward rules and `@check` queries, facts and patterns with named fields
  and templates, class hierarchies of predicates, the `no`, `notany`, `any`, `all`, and
  `notall` existential patterns, retraction, rule priorities, six agenda strategies,
  tracing, and graphing the rule network.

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

rules = Ruleset(:family)

@rule (grandparent, rules) begin
    parent(_x, _y)
    parent(_y, _z)
  =>
    println("$_x is a grandparent of $_z")
end

@facts (family_facts, rules) begin
    parent(bob, al)
    parent(al, ann)
end

@inference begin
    activate(rules)
    start_inference()
end
```

This prints:

```
bob is a grandparent of ann
```

## The language

- `Ruleset`, `@rule`, `@facts`, `@template`, and `@class` define rulesets, their rules and
  initial facts, the fields of facts, and the superclasses of predicates.
- Patterns match facts by position or by field, with variables (`_x`), wildcards (`_` and
  `__`), constraints, and the `no`, `notany`, `any`, `all`, and `notall` existential
  patterns.

## The engine

- `@inference` runs code in a new inference environment, or in a given one. `activate`
  adds a ruleset to it, and `start_inference` runs the rules.
- `@posit`, `retract`, `@replace`, and `@modify` change working memory, and `wm` prints it.
- `set_inference_strategy!` chooses how the agenda orders rules of the same priority, and
  `graph_network` draws the rule network.
- `@check` proves a pattern with the backward rules, and returns the bindings of each
  answer.
- `succeed`, `fail`, and `stop_simulation` stop an inference.

The [API reference](https://mdouglaswilliams.github.io/Retiform.jl/stable/api/) documents
each of them.

## Documentation

The [documentation](https://mdouglaswilliams.github.io/Retiform.jl/stable/) has an
introduction to rule-based inference, a tutorial, a reference for the rule language, a
walk-through of the examples, the rule networks of four of them, the API reference, and
notes on how the engine works. It describes the latest release; the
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

The [examples](examples) folder has eight complete programs. Run each one from this folder:

| Example | What it shows | Command |
|---------|---------------|---------|
| [Ancestors.jl](examples/Ancestors.jl) | Finds a person's ancestors in a family tree. It asks for a name; try `penelope`. | `julia --project=. examples/Ancestors.jl` |
| [AncestorsFields.jl](examples/AncestorsFields.jl) | The same search with named fields, templates, and `_parents[:mother]` to read a field. | `julia --project=. examples/AncestorsFields.jl` |
| [AncestorsClasses.jl](examples/AncestorsClasses.jl) | The same search with `mother` and `father` facts, declared with `@class` as kinds of `parent` and `ancestor`, so that one rule finds every ancestor. | `julia --project=. examples/AncestorsClasses.jl` |
| [AncestorsClassesBackward.jl](examples/AncestorsClassesBackward.jl) | The same classes with a backward rule, which proves a person's ancestors only when `check` asks for them. | `julia --project=. examples/AncestorsClassesBackward.jl` |
| [Towers.jl](examples/Towers.jl) | Solves the Towers of Hanoi for 6 rings in 63 moves, using goals and `no`/`all` patterns. Writes `towers.dot`. | `julia --project=. examples/Towers.jl` |
| [ReactorFields.jl](examples/ReactorFields.jl) | A translation of an OPS5 program that diagnoses nuclear reactor accidents, using fields, templates, `@modify`, and priorities in place of OPS5's LEX strategy. It asks for readings and questions. | `julia --project=. examples/ReactorFields.jl` |
| [Simple_Goal_Test.jl](examples/Simple_Goal_Test.jl) | Proves that alison is in a bad mood with backward rules and an `@check` query, tracing the goals and the facts proved. Writes `simple_goal_test.dot`. | `julia --project=. examples/Simple_Goal_Test.jl` |
| [Fizzbuzz.jl](examples/Fizzbuzz.jl) | Counts to 100 with a two-step rule cycle, using the `:complexity` strategy to pick FIZZBUZZ over FIZZ or BUZZ. | `julia --project=. examples/Fizzbuzz.jl` |

## Known limitations

- A backward rule whose goal has a variable that no precondition binds proves nothing for
  that variable.
- `@check` can't be used inside a rule action, and its pattern is a constant: to query a
  computed value, call `check` with a `Pattern`.
- A constraint in a backward rule that uses a goal variable that the wanted goal leaves
  unbound throws a `ConstraintError`.

## Development

Run the tests from this folder:

```
julia --project=. -e 'using Pkg; Pkg.test()'
```

There are 918 tests. They cover every source file, the engine running complete rulesets,
and the output of all eight examples. A consistency check also makes 500 runs of random
assertions, retractions and queries, and compares the result with an inference built from scratch.

On GitHub, the [CI workflow](.github/workflows/CI.yml) runs the tests on every push and
pull request: on Julia 1.10 and the latest release on Linux, and on the latest release on
Windows. It also builds the documentation, which runs its doctests, and for a push to
`main` publishes it to GitHub Pages.

## License

MIT, by M. Douglas Williams and [other contributors](Contributors.txt). See
[LICENSE.md](LICENSE.md).
