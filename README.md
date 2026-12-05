# Rules.jl

A hybrid forward and backward chaining rule-based inference engine and language in Julia.

## Status

Early development. Forward chaining works: rules, facts, existential patterns, retraction,
and agenda strategies. Backward chaining is not yet implemented, and the API may change.

## Example

Rules match facts and run actions, which can assert more facts:

```julia
using Rules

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
  f-3: doubled(1, 2)
  f-4: doubled(2, 4)
```

Variables start with an underscore, such as `_x`. A precondition can constrain its
variables, as in `number(_x > 1)`, and `no(<pattern>)` matches when no fact matches the
pattern. See the docstrings of `@rule`, `@facts`, `@posit`, and `@inference` for details.

The [examples](examples) folder has complete programs. To find someone's ancestors, run
this from this directory and enter a name such as `penelope`:

```
julia --project=. examples/Ancestors.jl
```

## Development

From this directory:

```julia
julia> ]            # enter Pkg mode
pkg> activate .
pkg> test
```

## License

MIT — see [LICENSE.md](LICENSE.md).
