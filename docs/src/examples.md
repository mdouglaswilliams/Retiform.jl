# Examples

The `examples` folder has eight complete programs. Run each one from the project folder,
for example:

```
julia --project=. examples/Fizzbuzz.jl
```

Each example defines a `main` function and only calls it when run as a script, so it can
also be loaded with `include` and run with different arguments.

```@setup examples
using Retiform

# Load an example into its own module, without running it
function load_example(file)
    m = Module()
    Base.include(m, joinpath(pkgdir(Retiform), "examples", file))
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

Tracing shows how the rules work together. Here is the same program with `trace` set to
`true`, entering `steven`, whose part of the tree is smaller:

```@example examples
mktemp() do path, io
    println(io, "steven")
    close(io)
    open(path) do input
        redirect_stdin(input) do
            @inference begin
                active_inference().trace = true
                activate(ancestors.ruleset)
                start_inference()
            end
        end
    end
end
nothing # hide
```

As in the [Tutorial](@ref), `>>>` and `<<<` mark facts as they are asserted and retracted,
`==>` and `<==` mark rule instances as they are added to the agenda and removed from it,
and `--- n: rule ---` marks each rule as it runs. In a rule instance such as
`print_ancestors(0:2)`, the first number is the rule's priority, and the second is the
place it sorts by, which for the `:depth` strategy is the order in which instances were
added. The trace shows:

- Each new request, such as `f-7: request(steven)`, adds two instances to the agenda: one
  of `print_ancestors`, if the person's parents are known, and one of `remove_request`,
  with priority -100.
- When `print_ancestors` handles a request, it retracts it, and that request's
  `remove_request` instance is removed from the agenda before it can run.
- `remove_request` only runs for `john` and `jason`, whose parents aren't known, and only
  once `print_ancestors` has nothing left to do.
- An unknown parent, written as `_` in the facts, is the value `nothing`, as in
  `parents(loree, nothing, jason)`.

The program:

```@eval
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "Ancestors.jl"), String)))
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
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "AncestorsFields.jl"), String)))
```

## Ancestors, with classes

`examples/AncestorsClasses.jl` finds the same ancestors with a
[class hierarchy](language.md#Classes) of predicates. Each `parents` fact becomes a `mother`
fact and a `father` fact, and four declarations say how they relate:

- `@class ruleset mother (parent)` and `@class ruleset father (parent)` make mothers and
  fathers parents, and `@class ruleset parent (ancestor)` makes parents ancestors.
- `find_ancestor` matches `ancestor(_parent, _ancestor)` and `parent(_name, _parent)`, and
  asserts `ancestor(_name, _ancestor)`. A `mother` or `father` fact matches both patterns,
  so this one rule finds every ancestor.
- `print_ancestor`, at priority -10, runs after they have all been found. It prints the
  predicate of the fact that matched `ancestor(_name, _person)`: `mother` or `father` for a
  parent, and `ancestor` for the facts that `find_ancestor` asserted.

For `penelope`, it prints her ten ancestors, in an order that depends on the strategy:

```
mary_elizabeth is an ancestor of penelope (ancestor)
homer is an ancestor of penelope (ancestor)
...
jeremy is an ancestor of penelope (father)
jessica is an ancestor of penelope (mother)
```

The program:

```@eval
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "AncestorsClasses.jl"), String)))
```

## Ancestors, with classes and backward chaining

`examples/AncestorsClassesBackward.jl` has the same classes and facts, but finds the
ancestors by [backward chaining](language.md#Backward-rules): nothing is proved until it is
asked for.

- `find_ancestor` is a backward rule, `ancestor(_name, _ancestor) <= parent(_name,
  _parent), ancestor(_parent, _ancestor)`. A goal for someone's ancestors reaches it, and
  its preconditions match their parents, as `mother` and `father` facts, and ask for the
  ancestors of each parent in turn.
- `main` asks for a name, and then calls `check(Pattern(:ancestor, (name, :_ancestor)))`.
  The answers are the bindings of `_ancestor` in every fact that matches the goal: the
  `mother` and `father` facts, through their classes, and the `ancestor` facts the rule
  proved.

For `penelope`, it prints her ten ancestors and `Found 10 ancestors in 13 rules fired`.
Only the ancestors of the people asked about are proved: for `loree`, whose only parent,
`jason`, has none, no rule fires.

The program:

```@eval
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "AncestorsClassesBackward.jl"), String)))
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

Here it is again for 2 rings, with `trace` set to `true`:

```@example examples
@inference begin
    active_inference().trace = true
    activate(towers.towers_rules)
    for i in 1:2
        @posit ring($i, left)
    end
    start_inference()
end
nothing # hide
```

The trace shows:

- Each move is planned before it is made. `rule_2` sets the goal `move(2, left, right)`,
  `rule_4` finds ring 1 in the way and replaces the goal with `move(1, left, middle)`, and
  `rule_3` makes that move.
- `@replace` retracts the old fact and then asserts the new one, and the agenda reacts to
  each. When `rule_4` replaces the goal, retracting `move(2, left, right)` briefly leaves
  no goal, so an instance of `rule_2` is added. Asserting `move(1, left, middle)` removes
  it again.
- In the same way, the instance of `rule_1`, `rule_1(100:11)`, is added when ring 1 leaves
  the middle peg, since every remaining ring is then on the right peg. It stays on the
  agenda because ring 1 lands on the right peg too, and with priority 100 it runs next.
- The inference stops with status `true`, which `succeed()` gives.

The program:

```@eval
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "Towers.jl"), String)))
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
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "Fizzbuzz.jl"), String)))
```

## Reactor accident diagnosis

`examples/ReactorFields.jl` is a translation of a sample OPS5 program by Michael Mauldin
(1984), based on William R. Nelson's REACTOR expert system (*Proceedings of AAAI*, 1982).
It asks for readings from a nuclear reactor's systems, classifies them, diagnoses the
accident, and then answers questions about how it reached its diagnosis.

Its facts have [fields](language.md#Fields), and each OPS5 `literalize` becomes a
[template](language.md#Templates) whose defaults of `nothing` stand for OPS5's `nil`:

- A `task` fact's `goal` field moves the program through four phases: `input`, `classify`,
  `diagnose`, and `explain`. Every rule matches the task with the goal of its phase, and
  the rule that ends a phase uses `@modify` to change the goal.
- In the `input` phase, `get_value`, `get_trend`, and `get_status` ask for the readings,
  and `@modify` records each one in a `fact`'s `raw_value`, `change`, or `status` field.
- In the `classify` phase, `classify_low` and `classify_high` mark a value low (below 33)
  or high (above 66), and `classify_decreasing` and `classify_increasing` mark a trend
  that changed by more than 3. Since every fact has a `raw_value` and a `change` field,
  usually `nothing`, their constraints check for `nothing` first, as in
  `raw_value=_raw:(!isnothing(_raw) && _raw < 33)`.
- In the `diagnose` phase, rules 1 to 4 draw conclusions about the systems, and rules 5 to
  9 name the accident. Each asserts `trace` facts that record the facts it used.
- In the `explain` phase, the program asks for a word. `facts` prints the traces, and a
  word such as `high` or `steady` prints the readings classified that way.

OPS5's LEX strategy ran a rule with more specific conditions before a more general one
that matched the same facts. Here, priorities do that: `classify_nominal` and
`classify_steady` have priority -5, so they only classify the readings that the other
rules didn't, and the rules that end a phase have priority -10, so they run after every
other rule of their phase.

As in the OPS5 program, `rule_4` tests the value of containment pressure, which only ever
has a trend, so it never runs, and neither does `rule_7`, which depends on it.

Here it is, with a rising primary coolant system temperature and a low feedwater flow, and
the questions `facts` and `low`:

```@example examples
reactor = load_example("ReactorFields.jl")
mktemp() do path, io
    # An id, hpis status, the old and new sg level, pcs temperature, pcs pressure, and
    # containment pressure, then steam flow, feedwater flow, containment radiation, and
    # the questions
    for line in ("run-1", "off", 50, 50, 50, 60, 50, 50, 50, 50, 50, 20, 50,
                 "facts", "low", "none")
        println(io, line)
    end
    close(io)
    open(path) do input
        redirect_stdin(input) do
            reactor.main()
        end
    end
end
nothing # hide
```

The program:

```@eval
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "ReactorFields.jl"), String)))
```

## Simple Goal Test

`examples/Simple_Goal_Test.jl` is a translation of the simple goal test of the Racket
Inference Collection, and the first example of [Backward rules](@ref). Its rules are all
backward rules: someone is in a bad mood if they are overworked or slept badly, and
overworked if they are lecturing and marking practicals, which alison is in February. The
only facts are the month and the year.

`main` asks whether alison is in a bad mood, and then whether bob is. Each query returns
the bindings of its answers: `[null_bindings]`, printed as
`Base.ImmutableDict{Symbol, Any}[Base.ImmutableDict()]`, when the pattern is proved, and an
empty vector when it isn't:

```julia
let result = @check bad_mood(alison)
    println("@check bad_mood(alison) = $result")
    if !isempty(result)
        println("Alison is in a bad mood.")
    else
        println("Alison is not (known to be) in a bad mood.")
    end
end
```

With the trace on, the output shows the goals being posted, `+++ g-1:` and so on, as each
rule needs the next, and then the rules proving them in turn, from `lecturing(alison)`
to `bad_mood(alison)`. For bob, `bad_mood(bob)` and `overworked(bob)` are posted, but nothing
proves them: only alison is lecturing, and no one slept badly. A rule instance shows the
goal it proves as `g-1`, `g-2`, and so on, after the facts it matched, `f-1`, `f-2`, and
so on. The rules for the weather and the economy are never wanted, so they never run.

```@example examples
simple_goal = load_example("Simple_Goal_Test.jl")
cd(mktempdir()) do # main writes the rule network graph
    simple_goal.main()
end
nothing # hide
```

The program:

```@eval
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "examples", "Simple_Goal_Test.jl"), String)))
```
