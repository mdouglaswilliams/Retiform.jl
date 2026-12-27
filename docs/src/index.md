# Retiform.jl

```@meta
DocTestSetup = :(using Retiform)
```

A hybrid forward and backward chaining rule-based inference engine and language in Julia.

You describe a problem as **facts** and **rules**. A rule's preconditions are patterns
that match facts, and its action is ordinary Julia code that can add, remove, or replace
facts. The engine finds every combination of facts that satisfies a rule, and runs the
rules one at a time until no more can run.

```jldoctest
julia> rules = Ruleset();

julia> @rule (double, rules) begin
           number(_x)
           =>
           @posit doubled(_x, $(2 * _x))
       end;

julia> @facts (numbers, rules) begin
           number(1)
           number(2)
       end;

julia> @inference begin
           activate(rules)
           start_inference()
           wm()
       end
Working Memory: 4 entries
  f-1: number(1)
  f-2: number(2)
  f-3: doubled(2, 4)
  f-4: doubled(1, 2)
```

## Status

Version 0.4.0, in early development. The API may change.

- **Works:** forward chaining. This includes rules with variables and constraints, facts
  and patterns with named fields and templates, the `no` and `all` existential patterns,
  retraction, rule priorities, six agenda strategies, tracing, and graphing the rule
  network.
- **Not yet implemented:** backward chaining.

## Where to go next

- [Background](@ref) introduces rule-based inference systems, and forward and backward
  chaining.
- The [Tutorial](@ref) builds a small program one step at a time.
- [The Rule Language](@ref) describes every part of the language.
- [Examples](@ref) walks through the five example programs.
- [The Rule Network](@ref) shows how rules are compiled into a network, with the networks
  of three examples.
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
