# Internals

This page explains how the engine works, for people working on Retiform.jl itself. None of
the names documented here are exported, and they may change at any time.

## Source files

| File | Contents |
|------|----------|
| `Retiform.jl` | The module, its exports, the `greet` banner, and the stop functions |
| `Variable.jl` | Recognizing variables and wildcards |
| `Factoid.jl` | The `Fact` and `Pattern` types, their equality, hashing, and display |
| `Assertion.jl` | An `Assertion`: a fact in working memory with its sequence number, and a `Goal`: a pattern posted for backward chaining |
| `Template.jl` | A `Template`: the fields and defaults of the facts with a predicate, and the checks of facts and patterns against it |
| `Bindings.jl` | Variable bindings, and the `Match` type that pairs them with assertions |
| `Counts.jl` | The match counts kept by existential join nodes |
| `Unify.jl` | Matching a pattern against a fact, and a goal against a backward rule's goal |
| `Rule_DSL.jl` | Rulesets, rules, and parsing the `@rule`, `@facts`, and `@template` macros |
| `Class.jl` | The `@class` macro, and the superclasses and subclasses of each predicate in an inference |
| `Network.jl` | The node types of the Rete network |
| `Inference.jl` | The `Inference` type, `@inference`, strategies, and printing |
| `Control.jl` | Asserting and retracting facts, building and running the network, goals and queries, the agenda, the main loop, and graphing |

## From a rule to a network

`@rule` parses each precondition into a [`Retiform.Clause`](@ref), which separates its
pattern into a match pattern and constraints. A constraint that only uses the
precondition's own variables is a match constraint. One that also uses earlier variables
is a join constraint. The macro turns each constraint, and the action, into an anonymous
function in the caller's module, so no code is evaluated with `eval`.

[`activate`](@ref) adds each rule to the current inference's Rete network, a graph of
nodes that facts flow through:

- A **match node** ([`Retiform.MatchNode`](@ref)) tests each fact with the pattern's
  predicate, or one of its subclasses, against one precondition's pattern and match
  constraints, and keeps those that match.
  Rules with an identical precondition share one match node, unless it has constraints:
  then they only share it if they use the same constraint functions.
- A **binding join node** ([`Retiform.BindingJoinNode`](@ref)) combines each match from
  the join node before it, on the left, with each match from its match node, on the right.
  It keeps the combinations in which shared variables have the same value and the join
  constraints hold. The first join node of every rule starts from the inference's initial
  join node, which holds one empty match.
- An **existential join node** ([`Retiform.ExistentialJoinNode`](@ref)) handles `no`,
  `any`, `all`, and `notall`; the parser turns `notany` into `no`. For each left match,
  it counts the right matches that join with it, in a [`Retiform.Counts`](@ref), and
  compares the count with zero, or with the number of facts that reach the match node:
  those with the pattern's predicate or one of its subclasses. It passes the left match on while the existential holds:
  `no` while the count is zero, `any` while it isn't, `all` while it equals the number of
  facts, and `notall` while it is less. It withdraws the left match when the existential
  stops holding.
- A **rule node** ([`Retiform.RuleNode`](@ref)) receives the complete matches for a rule,
  and puts a [`Retiform.RuleInstance`](@ref) for each on the agenda.

Join nodes without join constraints are shared between rules whose preconditions start
the same way. [The Rule Network](@ref) shows the networks of four of the examples, drawn
by [`graph_network`](@ref).

Each join node keeps its own copy of its inputs, a [`Retiform.JoinMemory`](@ref), with
the left matches and the right matches each indexed by the values of the variables both
sides bind. A new match is only compared with the matches on the other side that have the
same values, rather than with all of them, so a join on a shared variable takes time in
proportion to the matches it finds. The comparison still checks the values, as `true` and
`1` have the same index but do not join. With no shared variables, every match is
compared, as before. An existential join node uses the index for `no` and `any`, but `all`
and `notall` must look at every left match, as each change to its match node changes the
number they compare with.

The matches an index holds for one value are kept in a [`Retiform.Bucket`](@ref): a vector
while there are a few of them, which is cheap to make and to search, and an ordered set
past that, so that removing a match stays cheap when there are many.

A match node adds a match to the memories of all the join nodes it feeds before passing it
to any of them, and removes one from all of them first too. A rule can use one match node
twice, as in `no(b(_x))` followed by `b(_x)`, and a join node may then be passed a left
match while the match node is still passing on its own change.

## Asserting and retracting

Asserting a fact creates an [`Assertion`](@ref) with the next sequence number, and passes
it to each match node for its predicate and for each of its superclasses. A match travels down the network, joining with
other matches, until it reaches a rule node or fails to join. A node ignores a match it
already has, which can happen when a rule uses the same pattern twice.

Retracting a fact sends it down the same paths, removing every match that contains it and
any rule instance built from one. Existential join nodes may pass matches on when a
retraction makes a `no` pattern true.

Retraction finds the matches to remove through indexes, without searching. A match node
indexes its matches by the sequence number of their one assertion, or of their goal in a
goal match node. A binding join node indexes each joined match twice: by its right
match's assertion or goal, which is the joined match's first element, and by the sequence
numbers of its left match's elements, which are the rest. A match's goal counts as its
last element. An existential join node passes its left matches on unchanged, so the match it
removes is the left match itself.

## Classes

[`@class`](@ref) stores the direct superclasses of each class in the ruleset's `classes`.
When the ruleset is activated, [`Retiform.merge_classes!`](@ref) adds them to the
inference's `classes`, checks that no class is its own superclass, and works out two
closures: `class_ancestors`, each predicate followed by all of its superclasses, and
`class_descendants`, each predicate followed by all of its subclasses. A predicate without
classes is in neither, and stands for just itself, so an inference without classes does
what it did before.

- Asserting or retracting a fact visits the match nodes in `match_index` of each predicate
  in [`Retiform.predicate_ancestors`](@ref), and [`Retiform.unify`](@ref) accepts a fact
  whose predicate is a subclass of the pattern's.
- Sending a goal visits the goal match nodes in `goal_index` of each predicate in
  [`Retiform.predicate_descendants`](@ref), and [`Retiform.unify_goal`](@ref) accepts a
  rule whose goal's predicate is a subclass of the goal's.

When classes are added to an inference that already has facts, goals, or rules,
[`Retiform.match_new_classes!`](@ref) matches each fact against the match nodes of the
superclasses it has gained, and each goal against the goal match nodes of the subclasses it
has gained. It then requests goals for the left matches that the new subclasses' backward
rules may prove.

## The agenda and the main loop

The agenda is a sorted dictionary from priority to a queue of rule instances, highest
priority first. Within a priority, instances are ordered by the strategy's sort key: the
instance's sequence number, which goes up by one for each new instance, for `:depth` and
`:breadth`, the rule's specificity for `:complexity` and `:simplicity`, and its position in
its ruleset for `:order`.

Each queue is a sorted dictionary keyed by the instance's place, which is fixed when the
instance is created: the sort key, negated if the strategy runs the highest key first, and
then the sequence number, negated if `when_equal` is `:before`. Adding an instance, removing
one, and taking the first each take O(log n) time. Each rule node records the instance for
each of its matches, so a retraction finds the instance to remove without searching the
agenda, and undoing a failed assertion puts an instance back in its place by adding it
again.

[`start_inference`](@ref) repeatedly removes the first instance of the highest priority,
removes its match from the rule node, and calls the rule's action with the values of its
variables. Backward rule instances are on an agenda of their own, `backward_agenda`, and
the main loop takes from it first, while it has any. Stopping is done by throwing a
[`Retiform.StopSimulation`](@ref) exception, which the main loop catches.

## Goals

A backward rule's goal is its first precondition, and it has a match node of its own. Goal
match nodes are kept in the inference's `goal_index`, not its `match_index`, so facts never
reach them: they match goals. A goal is held as a [`Retiform.Goal`](@ref), a pattern that
may have variables, with a negative sequence number, counting down from -1, so that it
never equals an assertion's. A goal is kept in the inference's goal table, `goals`, under
the goal with its variables renamed `_g1`, `_g2`, and so on. A goal already in the table
is not posted again.

A backward rule's matches hold their goal in a field of their own, apart from their
assertions, so that the assertions stay a tuple of one type, which is fast to read. A
match shows its goal after its assertions, as `g-1`, `g-2`, and so on.

A goal match node passes a goal on when the goal unifies with its pattern
([`Retiform.unify_goal`](@ref)): a constant must equal a constant, a variable in the rule
binds a constant in the goal, and a variable in the goal is wanted for every value. So a
goal match can leave the rule's variables unbound, and a join with a goal match binds no
variables for sure.

Goals are posted from two places:

- [`check`](@ref) posts its pattern.
- A left match arriving at a join node posts a goal for the join node's pattern, with the
  left match's bindings filled in ([`Retiform.substitute`](@ref)), if the goal of a
  backward rule, for the pattern's predicate or one of its subclasses, could unify with it. Activating a backward rule posts the goals that forward rules
  already active want.

Posting a goal while a match is being propagated would start one propagation inside
another, so goals are queued in `pending_goals`, and sent through the goal match nodes by
[`Retiform.send_goals!`](@ref) at safe points: after an assertion, a retraction, an
activation, and starting the inference. A goal posted during an assertion that fails is
dropped with it.

Running a backward rule instance asserts its goal, with its bindings filled in, and then
runs its action. If the goal still has a variable, the instance proves nothing. The rule
node keeps the matches of its instances that have run, by the fact each proved, in
`spent`. When the fact has been retracted and a goal that matches it is sent again, the
matches that still hold go back on the agenda, so that the fact can be proved again. Doing
this when the goal is wanted, rather than when the fact is retracted, keeps a rule that
consumes a proved fact from getting it back at once.

The docstrings of the internal names are on two pages: [Internal API:
Language](internal_api.md) and [Internal API: Engine](internal_api_engine.md).
