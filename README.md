# Rules.jl

A hybrid forward and backward chaining rule-based inference engine and language in Julia.

You describe a problem as **facts** and **rules**. A rule's preconditions are patterns
that match facts, and its action is ordinary Julia code that can add, remove, or replace
facts. The engine finds every combination of facts that satisfies a rule, and runs the
rules one at a time until no more can run.

## Status

Version 0.1.0, in early development. The API may change.

- **Works:** forward chaining. This includes rules with variables and constraints, the
  `no` and `all` existential patterns, retraction, rule priorities, six agenda strategies,
  tracing, and graphing the rule network.
- **Not yet implemented:** backward chaining.

## Installation

Rules.jl is not registered. To try it, clone this repository and, from its folder, run:

```
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

To use it from another project, add it by path:

```julia
using Pkg
Pkg.develop(path="path/to/Rules")
```

It needs Julia 1.10 or later. It's tested on Julia 1.13.

## Example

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

## The rule language

**Facts** have a predicate and arguments, such as `ring(3, left)`. In `@facts`, `_` stands
for a missing value.

**Patterns** look like facts but can also contain:

- variables, which start with an underscore, such as `_x`. A variable that appears twice
  must have the same value in both places;
- `_`, which matches any one argument, and `__`, which matches the rest;
- constraints, such as `_x > 3`, `1 < _x < 5`, `_peg !== :right`, or a Boolean expression
  written `_n:(_n % 3 === 0)`. A constraint may use variables from earlier preconditions.

**Rules** are written:

```julia
@rule (<name>, <ruleset> [, priority = <n>]) begin
    <precondition>...
  =>
    <action>...
end
```

A precondition is one of:

- a pattern;
- `_v = <pattern>`, which binds `_v` to the matching fact so the action can change it;
- `no(<pattern>)`, which holds when no fact matches;
- `all(<pattern>)`, which holds when every fact with that predicate matches.

**Actions** can use these:

| Call                         | Effect                                                  |
|------------------------------|---------------------------------------------------------|
| `@posit p(...)`              | Assert a fact. `$(expr)` inserts the value of `expr`.   |
| `retract(_v)`                | Remove a fact.                                          |
| `@replace(_v, p(...))`       | Remove a fact and assert another in its place.          |
| `succeed()`, `fail()`        | Stop the inference with the status `true` or `false`.   |
| `stop_simulation()`          | Stop the inference with the status `nothing`.           |

**Running** happens inside `@inference begin ... end`, which creates an inference:

| Call                              | Effect                                             |
|-----------------------------------|----------------------------------------------------|
| `activate(ruleset)`               | Add the rules, and assert the ruleset's facts.     |
| `set_inference_strategy!(s)`      | Choose how rules of equal priority are ordered.    |
| `start_inference()`               | Run rules until none can run, and return the stop status. |
| `wm()`                            | Print the working memory.                          |
| `graph_network("file.dot")`       | Write the rule network as a GraphViz file.         |

Rules with higher priority run first. Among rules of equal priority, the strategy decides:
`:depth` (newest first, the default), `:breadth` (oldest first), `:complexity` (most
specific rule first), `:simplicity` (least specific first), `:order` (first defined
first), or `:random`.

Set `active_inference().trace = true` to print each assertion, retraction, and rule as it
runs.

## Examples

The [examples](examples) folder has three complete programs. Run each one from this folder:

| Example | What it shows | Command |
|---------|---------------|---------|
| [Ancestors.jl](examples/Ancestors.jl) | Finds a person's ancestors in a family tree. It asks for a name; try `penelope`. | `julia --project=. examples/Ancestors.jl` |
| [Towers.jl](examples/Towers.jl) | Solves the Towers of Hanoi for 6 rings in 63 moves, using goals and `no`/`all` patterns. Writes `towers.dot`. | `julia --project=. examples/Towers.jl` |
| [Fizzbuzz.jl](examples/Fizzbuzz.jl) | Counts to 100 with a two-step rule cycle, using the `:complexity` strategy to pick FIZZBUZZ over FIZZ or BUZZ. | `julia --project=. examples/Fizzbuzz.jl` |

## How it works

The engine is built on a Rete network, so adding or removing a fact only updates the
matches that it affects. Match nodes test facts against single patterns, and rules with an
identical pattern share them. Join nodes combine matches across preconditions, and
existential join nodes count matches for `no` and `all`. Rule nodes put complete matches on
the agenda.

[Overview.md](Overview.md) describes the language, the engine, the source files, and the
examples in more detail.

## Known limitations

- Backward chaining is not implemented.
- `no` and `all` are the only existentials.
- Defining a rule a second time adds a copy rather than replacing it.
- A pattern cannot match `nothing` by name.
- `__` is accepted in the middle of a pattern, where it doesn't work as documented.
- Each example runs as soon as it's loaded.

## Development

Run the tests from this folder:

```
julia --project=. -e 'using Pkg; Pkg.test()'
```

There are 310 tests. They cover every source file, the engine running complete rulesets,
and the output of all three examples.

## License

MIT, by M. Douglas Williams and [other contributors](Contributors.txt). See
[LICENSE.md](LICENSE.md).
