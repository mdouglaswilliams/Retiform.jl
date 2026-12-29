# Retiform.jl

```@meta
DocTestSetup = :(using Retiform)
```

```@docs
Retiform
```

## Status

Version 0.5.0, in early development. The API may change.

- **Works:** forward and backward chaining. This includes rules with variables and
  constraints, backward rules and `@check` queries, facts and patterns with named fields
  and templates, class hierarchies of predicates, the `no`, `notany`, `any`, `all`, and
  `notall` existential patterns, retraction, rule priorities, six agenda strategies,
  tracing, and graphing the rule network.

## Where to go next

- [Background](@ref) introduces rule-based inference systems, and forward and backward
  chaining.
- The [Tutorial](@ref) builds a small program one step at a time.
- [The Rule Language](@ref) describes every part of the language.
- [Examples](@ref) walks through the seven example programs.
- [The Rule Network](@ref) shows how rules are compiled into a network, with the networks
  of four examples.
- The [API Reference](@ref) documents every exported name.
- [Internals](@ref) explains how the engine works, for contributors.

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

It needs Julia 1.10 or later, and is tested on Julia 1.13.

## License

MIT, by M. Douglas Williams and other contributors.
