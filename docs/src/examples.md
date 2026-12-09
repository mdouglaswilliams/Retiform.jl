# Examples

The `examples` folder has four complete programs. Run each one from the project folder,
for example:

```
julia --project=. examples/Fizzbuzz.jl
```

Each example defines a `main` function and only calls it when run as a script, so it can
also be loaded with `include` and run with different arguments.

```@setup examples
using RuleEngine

# Load an example into its own module, without running it
function load_example(file)
    m = Module()
    Base.include(m, joinpath(pkgdir(RuleEngine), "examples", file))
    return m
end
```

## Ancestors

`examples/Ancestors.jl` finds all the known ancestors of a person in a small family tree.
Its facts give each person's mother and father, with `_` where a parent is unknown.

- `initialize` has no preconditions, so it runs first. It asks for a name, and asserts a
  `request` fact for it.
- `print_ancestors` matches a request and that person's `parents` fact. It prints each
  known parent, asserts a request for each one, and retracts the request it has handled.
- `remove_request` has priority -100, so it runs only when no other rule can. It retracts
  a request for someone whose parents are not known.

With the default `:depth` strategy, the newest requests are handled first. A father's request
is asserted after the mother's, so the search follows the father's side of the tree to its
end before the mother's. Here it is, entering `penelope`:

```@example examples
ancestors = load_example("Ancestors.jl")
mktemp() do path, io
    println(io, "penelope")
    close(io)
    open(path) do input
        redirect_stdin(input) do
            ancestors.main()
        end
    end
end
nothing # hide
```

The program:

```@eval
using Markdown, RuleEngine
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(RuleEngine), "examples", "Ancestors.jl"), String)))
```

## Ancestors, with named fields

`examples/AncestorsFields.jl` is the same program written with [fields](language.md#Fields)
and [templates](language.md#Templates), and prints the same output.

- `@template ruleset parents(name, mother=nothing, father=nothing)` declares the fields of
  a `parents` fact. An unknown parent is left out, as in `parents(name=loree,
  father=jason)`, and the template gives it the value `nothing`.
- `print_ancestors` matches `parents(name=_name)` without naming the parents, and reads
  them in its action as `_parents[:mother]` and `_parents[:father]`.
- A misspelled field in a pattern, such as `parents(nmae=_name)`, is an error when the
  ruleset is activated, rather than a pattern that never matches.

The program:

```@eval
using Markdown, RuleEngine
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(RuleEngine), "examples", "AncestorsFields.jl"), String)))
```

## Towers of Hanoi

`examples/Towers.jl` solves the Towers of Hanoi with four rules from Tim O'Shea and Marc
Eisenstadt's *Artificial Intelligence: Tools, Techniques, and Applications* (Harper & Row,
1984). The rings start on the left peg and must all move to the right peg, one at a time,
never putting a larger ring on a smaller one.

The rules work by setting goals, which are `move` facts:

- `rule_1`, with priority 100, uses `all(ring(_, right))` to notice when every ring is on
  the right peg, and stops with `succeed()`.
- `rule_2` runs when there is no goal: `no(move(__))`. It sets the goal of moving the
  largest ring that is not yet on the right peg to the right peg.
- `rule_3` achieves a goal when nothing is on top of the ring and no smaller ring is on the
  peg it is moving to. It prints the move and replaces the ring's fact.
- `rule_4` runs when a goal is blocked. It replaces the goal with one that moves the
  largest blocking ring to the third peg, out of the way.

Together they find the shortest solution, 2ⁿ − 1 moves for n rings. Here it is for 3
rings. The program also writes its rule network to
`towers.dot`.

```@example examples
towers = load_example("Towers.jl")
cd(mktempdir()) do
    towers.main(3)
end
nothing # hide
```

The program:

```@eval
using Markdown, RuleEngine
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(RuleEngine), "examples", "Towers.jl"), String)))
```

## Fizz Buzz

`examples/Fizzbuzz.jl` counts from 1 to 100, printing FIZZ for multiples of 3, BUZZ for
multiples of 5, FIZZBUZZ for multiples of both, and the number otherwise. A `step` fact
switches it between two steps:

- In the `classify` step, one of four rules prints the output for the number and switches
  to the `increment` step. For 15, 30, and so on, `fizz`, `buzz`, `fizzbuzz`, and `number`
  all match. The example uses the `:complexity` strategy, so `fizzbuzz`, the rule with the
  most specific preconditions, runs first.
- In the `increment` step, `increment` replaces the number with the next one and switches
  back to `classify`.
- `terminate`, with priority 100, stops the cycle at 100 by retracting both facts.

Here are the first lines of its output:

```@example examples
fizzbuzz = load_example("Fizzbuzz.jl")
output = mktemp() do path, io
    redirect_stdout(() -> fizzbuzz.main(), io)
    close(io)
    read(path, String)
end
print(join(first(split(output, '\n'), 17), '\n'))
```

The program:

```@eval
using Markdown, RuleEngine
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(RuleEngine), "examples", "Fizzbuzz.jl"), String)))
```
