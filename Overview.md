# Rules.jl: Project Overview

Rules.jl is a rule-based inference engine and rule language written in Julia, by
M. Douglas Williams and other contributors, under the MIT License. It is meant to be a
hybrid engine that does both forward and backward chaining. Forward chaining works today.
Backward chaining is not implemented yet. The package is at version 0.1.0, in early
development, and its API may still change.

A program written with Rules.jl has three parts:

- **Facts**: pieces of data, such as `parents(penelope, jessica, jeremy)`.
- **Rules**: patterns that match facts, and actions to run when they all match.
- **An inference**: the running state that holds the facts, matches them against the
  rules, and decides which rule to run next.

## A short example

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

The `double` rule matches every `number` fact and adds a `doubled` fact for it. At the end,
`wm()` prints the working memory:

```
Working Memory: 4 entries
  f-1: number(1)
  f-2: number(2)
  f-3: doubled(1, 2)
  f-4: doubled(2, 4)
```

## The rule language

### Facts and patterns

A fact has a predicate and a list of arguments, such as `ring(3, left)`. Arguments can be
numbers, strings, symbols, or `nothing`, which means "no value". In `@facts`, an underscore
(`_`) stands for `nothing`.

A pattern looks like a fact but can also contain:

- **variables**, which start with an underscore, such as `_x`. A variable matches any value
  and binds it. If the same variable appears twice, both places must hold the same value.
- **wildcards**: `_` matches any single argument without binding it, and `__` matches one
  or more trailing arguments.

### Rules

A rule is defined with `@rule`:

```julia
@rule (<name>, <ruleset> [, priority = <n>]) begin
    <precondition>...
  =>
    <action>...
end
```

A precondition can be:

- **a pattern**, such as `parents(_name, _mother, _father)`;
- **an assigned pattern**, such as `_request = request(_name)`, which binds `_request` to the
  matching fact so that the action can retract or replace it;
- **an existential**: `no(<pattern>)` is true when no fact matches the pattern, and
  `all(<pattern>)` is true when every fact with that predicate matches it.

A pattern argument can also carry a constraint:

- a comparison, such as `_x > 3`, `1 < _x < 5`, or `_peg !== :right`;
- any Boolean expression, written `_x:(<expression>)`, such as `_n:(_n % 3 === 0)`.

A constraint may also use variables bound by earlier preconditions.

The action is ordinary Julia code. It can read the rule's variables and change working
memory with these functions:

- `@posit p(...)` asserts a fact. A symbol in the fact is taken literally, a variable is
  replaced by its value, and `$(<expression>)` inserts the value of any expression.
- `retract(assertion)` removes a fact.
- `@replace(assertion, p(...))` retracts one fact and asserts another.
- `succeed()`, `fail()`, and `stop_simulation()` stop the inference with the status `true`,
  `false`, or `nothing`.

`@facts (<name>, <ruleset>) begin ... end` lists facts that are asserted when the ruleset
is activated.

### Running an inference

`@inference begin ... end` creates a new inference and makes it the current one while the
block runs. Inside the block:

- `activate(ruleset)` adds the ruleset's rules to the inference and asserts its initial
  facts.
- `set_inference_strategy!(strategy)` chooses how rules of equal priority are ordered.
- `start_inference()` runs rules until none are left to run, a rule stops the inference,
  or an optional iteration limit is reached. It returns the stop status.
- `wm()` prints the working memory.
- `graph_network("file.dot")` writes the inference's rule network as a GraphViz file.

## How the engine works

The engine uses a Rete network, which matches facts against rules incrementally. When a
fact is added or removed, only the affected matches are updated, instead of checking every
rule against every fact again. The network has four kinds of node:

- **Match nodes** test each new fact against one precondition pattern and its own
  constraints. Rules that use an identical pattern share one match node.
- **Binding join nodes** combine the matches of earlier preconditions with those of the
  next one, keeping only the combinations whose shared variables agree and whose
  constraints hold.
- **Existential join nodes** handle `no` and `all`. They count how many facts join with each
  earlier match, and pass a match on or withdraw it as the count changes.
- **Rule nodes** collect the complete matches for a rule. Each new one becomes a rule
  instance on the agenda.

The **agenda** holds the rule instances that are ready to run. The instance with the highest
priority runs first. Among instances of equal priority, the inference's strategy decides:

| Strategy      | Runs first                                          |
|---------------|-----------------------------------------------------|
| `:depth`      | the most recently added (the default)               |
| `:breadth`    | the oldest                                          |
| `:complexity` | the rule with the most specific preconditions       |
| `:simplicity` | the rule with the least specific preconditions      |
| `:order`      | the rule defined first                              |
| `:random`     | an instance chosen at random                        |

A rule instance runs only once. If a fact that it matched is retracted before it runs, the
instance is removed from the agenda.

## Source files

All the code is in `src/`:

| File            | Contents                                                              |
|-----------------|-----------------------------------------------------------------------|
| `Rules.jl`      | The module, its exports, the `greet` banner, and the stop functions   |
| `Variable.jl`   | Recognizing variables and wildcards                                   |
| `Factoid.jl`    | The `Fact` and `Pattern` types, their equality, hashing, and display  |
| `Assertion.jl`  | An `Assertion`: a fact in working memory with its sequence number     |
| `Bindings.jl`   | Variable bindings, and the `Match` type that pairs them with facts    |
| `Counts.jl`     | Match counts used by existential join nodes                           |
| `Unify.jl`      | Matching a pattern against a fact                                     |
| `Rule_DSL.jl`   | Rulesets, rules, and the `@rule` and `@facts` macros                  |
| `Network.jl`    | The node types of the Rete network                                    |
| `Inference.jl`  | The `Inference` type, `@inference`, strategies, and printing          |
| `Control.jl`    | Asserting and retracting facts, building and running the network, the agenda, the main loop, and graphing |

The package depends on two other packages: OrderedCollections and DataStructures.

## Examples

The `examples/` folder has three complete programs. Each one runs when it is loaded, for
example with `julia --project=. examples/Fizzbuzz.jl`.

### Ancestors (`examples/Ancestors.jl`)

Finds all the known ancestors of a person in a small family tree. Its facts record each
person's mother and father, using `_` where a parent is unknown, such as
`parents(loree, _, jason)`.

- `initialize` has no preconditions, so it runs first. It asks for a name and asserts a
  `request` fact for it.
- `print_ancestors` matches a request and that person's `parents` fact. It prints each known
  parent as an ancestor, asserts a request for each one, and retracts the request it handled.
- `remove_request` has priority -100, so it runs only when nothing else can. It retracts a
  request for someone whose parents are unknown.

For `penelope`, it finds 10 ancestors. With the default `:depth` strategy, it follows the
mother's side of the tree to its end before going back to the father's side.

### Towers of Hanoi (`examples/Towers.jl`)

Solves the Towers of Hanoi puzzle with four rules adapted from O'Shea and Eisenstadt's
*Artificial Intelligence: Tools, Techniques, and Applications* (Harper & Row, 1984). The
rings start on the left peg and must all move to the right peg, one at a time, never
putting a larger ring on a smaller one.

- `rule_1` (priority 100) uses `all(ring(_, right))` to notice when every ring is on the
  right peg. It then prints "Problem solved" and calls `succeed()`.
- `rule_2` runs when there is no current goal. It sets a goal of moving the largest ring
  not yet on the right peg to the right peg.
- `rule_3` carries out the goal when nothing is on top of the ring and no smaller ring is on
  the destination peg. It prints the move and updates the ring's position.
- `rule_4` runs when the goal is blocked. It replaces the goal with one that moves the
  largest blocking ring to the third peg, out of the way.

The program solves the puzzle for 6 rings in the minimum 63 moves, and writes its rule
network to `towers.dot`. It shows `no` and `all` existentials, constraints that refer to
other preconditions, and goal-driven rules.

### Fizz Buzz (`examples/Fizzbuzz.jl`)

Counts from 1 to 100, printing FIZZ for multiples of 3, BUZZ for multiples of 5, FIZZBUZZ
for multiples of both, and the number otherwise. It runs as a two-step cycle, recorded in a
`step` fact:

- In the `classify` step, one of four rules prints the right output and switches to the
  `increment` step. The numbers 15, 30, and so on match `fizz`, `buzz`, `fizzbuzz`, and
  `number` all at once. The example uses the `:complexity` strategy, so `fizzbuzz`, which
  has the most specific preconditions, runs first.
- In the `increment` step, `increment` replaces `number(n)` with `number(n + 1)` and
  switches back to `classify`.
- `terminate` (priority 100) stops the cycle at 100 by retracting both facts.

## Tests

`test/runtests.jl` has 310 tests. They cover each part of the package, the engine running
complete rulesets, and all three examples, whose output is checked. Run them from the
project folder with:

```
julia --project=. -e 'using Pkg; Pkg.test()'
```

The tests run on Julia 1.13. The package declares support for Julia 1.10 and later, but
1.10 has not been tested.

## Current limitations

- Backward chaining is not implemented.
- `no` and `all` are the only existentials that `@rule` accepts.
- Defining a rule again adds a second copy instead of replacing it.
- A pattern cannot match the value `nothing` by name.
- `__` is accepted in the middle of a pattern, where it does not work as described.
