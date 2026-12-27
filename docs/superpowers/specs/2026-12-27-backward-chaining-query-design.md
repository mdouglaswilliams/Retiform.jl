# Backward chaining and the query API: design

Branch `backward-chaining`, draft PR #2. Written 2026-12-27.

## Intent

Retiform is a hybrid forward and backward chaining engine in name, but only forward
chaining works: `activate` refuses backward rules. This design adds backward chaining as
the Racket Inference Collection has it, sharing one rule network, agenda and working
memory with forward chaining, so that the two work as one hybrid engine rather than two
engines side by side.

The first program it must run is `examples/Simple_Goal_Test.jl`, which asks whether
`bad_mood(alison)` holds given `month(february)` and `year(2023)`, through backward rules
such as

```julia
@rule (rule_4, ruleset) begin
    bad_mood(_name)
  <=
    overworked(_name)
end
```

## What the user decided

- **The query is `@check <pattern>`**, as the user wrote it in
  `examples/Simple_Goal_Test.jl`: `@check bad_mood(alison)` inside `@inference`, after
  `activate`.
- **A query returns the bindings for each distinct answer.** A query of `bad_mood(_who)`
  returns one entry per distinct set of bindings of the query's variables, such as
  `_who => alison`, however many rules prove it. No entries means not proved. A query
  with no variables returns one empty entry if the goal is proved. Asking again gives the
  same answers.
- **Proved facts are asserted into working memory**, like Racket: forward rules react to
  them, and later queries find them.
- **Backward chaining starts both ways**, like Racket: explicitly from a query, and
  implicitly when a forward rule needs a fact that backward rules could prove.
- **Goals go through the rule network**, like Racket: a goal is a request that flows
  through the same network, matched by backward rules' goal match nodes, and backward rule
  instances go on the same agenda.
- **Backward rule instances run first**, before any forward rule instance whatever its
  priority, so a proof arrives before forward rules that depend on it act.
- **A posted goal lasts for the rest of the inference.** A fact asserted later can still
  prove it, at the next `start_inference` or query.

## Goals, non-goals, anti-goals

Goals:
- The query API, explicit and implicit backward chaining, and backward rules activated
  alongside forward ones in the same ruleset.
- Priorities, strategies, tracing, and `graph_network` apply to backward rules too.
- The Simple Goal Test example runs and gives the expected answers, with a test.

Non-goals:
- Truth maintenance. A proved fact stays when a fact it rests on is retracted, as facts
  asserted by forward rules do today.
- Proof trees: a query returns bindings, not the facts or rules a proof used.
- Performance work beyond not doing obviously repeated work.

Anti-goals (failure even if it works):
- A query that loops forever on recursive rules such as
  `ancestor(_x, _z) <= parents(_x, _y), ancestor(_y, _z)`.
- Asserting facts in the middle of propagating a match. The engine's undo of a failed
  assertion relies on propagation not re-entering itself.
- Any change in behavior for rulesets with only forward rules: all current tests pass
  unchanged.

## Approaches considered

- **A. Goals through the rule network (chosen).** A goal is a request that flows through
  the network to backward rules' goal match nodes; backward rule instances go on the
  agenda; running one asserts the proved fact. One engine, with priorities, strategies,
  tracing, graphing, and the consistency check applying to both directions, and goals
  handled through the agenda, so nothing is asserted mid-propagation. This is how Racket
  describes its engine. It costs the most new machinery, and needs loop protection.
- **B. A separate recursive prover, like Prolog.** Simpler, with per-proof bindings natural,
  but backward rules would bypass the agenda and strategies, and implicit chaining would
  have to run the prover, and assert facts, in the middle of propagation. Two engines
  sharing working memory, not a hybrid. Rejected.
- Proving everything provable at activation was rejected: it is forward chaining in
  disguise, and cannot stop on infinite goal trees.

## The design

### Backward rules

A backward rule has exactly one goal clause, before `<=`, then its preconditions, and
optionally `=>` and an action:

```julia
@rule (rule_1, ruleset) begin
    overworked(_name)
  <=
    lecturing(_name)
    marking_practicals(_name)
end
```

The parser already reads this form and marks the rule `:backward`. `@rule` now throws an
`ArgumentError` for more than one goal clause, or for a goal clause that is existential or
binds an assertion variable (`_f = ...`). *My call:* one goal per rule keeps "running the
rule proves this fact" unambiguous.

`activate` no longer refuses backward rules. A ruleset can mix forward and backward
rules.

### The query API

```julia
results = @check bad_mood(_who)    # Vector{Bindings}
check(pattern::Pattern)             # the function form
```

`check` is Racket's name for the same operation. `@check` takes a pattern written as in a
precondition, with variables, wildcards, and constants, but no constraints. It needs an
active inference with the rulesets activated, as `@posit` does. The function form takes a
`Pattern` value. Both return a `Vector{Bindings}` of the query's variables, one entry per
distinct answer, in the order of the facts' assertions.

A query:
1. Starts the inference if it has not started (sends the initial empty match through the
   network, as `start_inference` does first), so that rules activated by the program can
   match.
2. Posts the goal (below).
3. Runs backward rule instances from the agenda, as `start_inference` runs instances,
   until no backward rule instance is left. Each run asserts its proved fact.
4. Returns the distinct bindings from unifying the query's pattern with each fact in
   working memory that it matches (`unify` in `src/Unify.jl`). Facts proved earlier, or
   asserted by the program, count the same as facts this query proved.

So `isempty(@check p(...))` means "not proved".

*My call:* during a query, forward rule instances stay on the agenda; they run at the next
`start_inference`, as they would for any fact asserted outside a rule. This keeps a query
from setting off unrelated forward work, and keeps its result to what was asked.

*My call:* `@check` inside a rule action throws an `ArgumentError` for now. A rule that
needs a fact proved gets it through implicit backward chaining instead. Allowing it would
mean running a query's loop inside the main loop, with the instance being run, an
`iterations` limit, or a stop in the middle of it to handle.

### Goals in the network

A goal is a pattern, such as `bad_mood(alison)` or `bad_mood(_who)`. The inference keeps a
table of the goals it has posted, for the rest of the inference: goals are never withdrawn,
not even when the match that posted an implicit goal is retracted. Posting a goal that is
already in the table, up to the names of its variables, does nothing more. This is the loop
protection: a recursive rule posts `ancestor(milton, _z)` at most once.

As goals last, a fact asserted after a query can still prove them. After
`@check bad_mood(_who)`, asserting `slept_badly(bob)` puts an instance of rule_5 on the
agenda, and the next `start_inference` or query proves `bad_mood(bob)` without being
asked.

*My call:* goals posted while asserting a fact that then fails, because a constraint threw,
are removed with the rest of that assertion's effects, as its agenda changes already are.
The engine promises that a failed assertion leaves no trace, and this keeps that true.

*My call on where goals live:* in the inference's goal table, not in working memory, so
`wm()`, forward rules, and existing tests do not see them.

A backward rule's goal clause gets a goal match node (already built, drawn as a hexagon).
Posting a goal propagates it to each goal match node whose pattern unifies with it, as a
match whose bindings are the unifier's bindings for the rule's goal variables. From there
it joins with the rule's preconditions like any match, and a complete match puts a
backward rule instance on the agenda. Goals posted before a backward rule is activated
reach it at activation, as facts do.

### Running a backward rule

Running a backward rule instance asserts its goal clause with the instance's bindings, then
runs its action, if any. If a goal variable is still unbound (for example
`marking_practicals(_name) <= month(february)` reached through the goal
`marking_practicals(_who)`), the rule cannot prove that goal: the instance is skipped, and
the trace says so. *My call:* asserting a fact with a variable in it is not possible, and
guessing a value would be wrong.

### Implicit backward chaining

When a left match reaches a join node, binding or existential, whose match node's pattern
unifies with some active backward rule's goal pattern, the engine posts that pattern
with the left match's bindings filled in. Posting only records the goal and propagates it
to goal match nodes, which can only add instances to the agenda, so nothing is asserted
during propagation. The proved facts arrive later, when the instances run, and join with
the waiting left match as ordinary facts do.

*My call:* existential join nodes post goals too. Otherwise `no(bad_mood(_x))` would hold
for something backward rules could prove, which would make the result depend on whether
something happened to ask first.

### Agenda, strategies, and tracing

Backward rule instances go on the same agenda, but all of them run before any forward
rule instance, whatever its priority. Among themselves, backward instances are ordered by
priority and strategy like forward ones, and so are forward instances. So under any
strategy, a forward rule with `no(bad_mood(_x))` does not run while a backward rule that
could prove `bad_mood(_x)` is waiting. `start_inference` therefore runs backward instances
whenever there are any. In the trace:
- `+++ goal: <pattern>` when a goal is posted (*my call on the marker*)
- `>>> f-N: <fact>` when a proved fact is asserted, or `=== f-N: <fact>` when it was
  already there, as for `@posit`
- `--- skip <instance>: <variable> is unbound` for a skipped instance.

### Graphing

`graph_network` already draws goal match nodes as hexagons. Goal posting adds no nodes; a
join node whose pattern can be proved by backward rules may be marked, at the builder's
discretion.

## Left to the builder

- The data structures for the goal table and goal propagation, and how a query knows
  which agenda instances are "relevant" (for example, instances descended from goals the
  query posted).
- Whether `check` lives in `Control.jl` or a new file.
- How the consistency check is extended to backward rules.
- Docstrings, and the docs: the language page's backward-rule section, the tutorial, the
  README, and the home page Status.

## How we'll know it works

- `examples/Simple_Goal_Test.jl` answers `@check bad_mood(alison)` with one empty entry,
  and `@check bad_mood(_who)` with `[_who => alison]`, and asserts the facts it proved,
  visible in `wm()`. Asking again gives the same answers.
- A recursive ancestors query terminates, with one result per distinct ancestor.
- A forward rule with `no(...)` of a provable fact does not run before the proof, under
  every strategy.
- A forward rule whose precondition backward rules can prove fires after
  `start_inference` without an explicit query.
- All current tests pass unchanged, and the consistency check still passes with backward
  rules added to it.
