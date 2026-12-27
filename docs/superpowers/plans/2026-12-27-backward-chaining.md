# Backward Chaining Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Backward rules (`<goal> <= <preconditions>`) and the `@check` query, sharing one rule network, agenda, and working memory with forward rules, with forward rules also starting backward chaining by themselves.

**Architecture:** A goal is a pattern recorded in a goal table and sent, as a match, into goal match nodes: the match nodes of backward rules' goal clauses, kept apart from fact match nodes. From there it joins with the rule's preconditions like any match, and complete matches become backward rule instances on a separate agenda that always runs first. Running one asserts the proved fact. Goals are queued while matches propagate and sent out only at safe points, so propagation never re-enters itself and no fact is asserted mid-propagation.

**Tech Stack:** Julia 1.10+, DataStructures.jl, OrderedCollections.jl, Test.

**Spec:** `docs/superpowers/specs/2026-12-27-backward-chaining-query-design.md`

## Global Constraints

- Branch `backward-chaining`. Push after each task, so draft PR #2's CI runs.
- All 728 existing tests pass unchanged after every task. A forward-only ruleset behaves exactly as before.
- `src/*.jl` and `test/runtests.jl` have CRLF line endings: edit them so they stay CRLF (Python or the Edit tool, never `sed -i`). Docs and examples are LF.
- Existing trace lines are unchanged. The new ones are exactly `+++ goal: <pattern>` and `--- skip <rule instance>: <variable> is unbound`.
- Results are `Vector{Bindings}`: one entry per distinct answer, in the order of the facts' assertions.
- Commit messages end with the `Co-Authored-By` line the session's attribution reminder gives.

## Review Focus

1. **Re-checking after a proved fact is retracted.** `@posit` facts, `@check g(a)` proves `g(a)`, `retract` it, then `@check g(a)` again. Expected: proved again, `[null_bindings]`. The goal is already posted and its instance has already run, so without care it returns `[]`. Pinned in Task 5.
2. **A query with a repeated variable**, `@check p(_x, _x)`. Expected: only facts whose two arguments are equal. Pinned in Task 6.
3. **A query by field**, `@check person(name=_n)` with a template. Expected: it works like a field pattern in a precondition, defaults included. Pinned in Task 6.
4. **A backward rule with an action** (`<= ... => ...`). Expected: the fact is asserted first, then the action runs with the instance's bindings. Pinned in Task 5.
5. **A query with constraints or an existential**, such as `@check p(_x > 1)` or `@check no(p(_x))`. Expected: an `ArgumentError` when the macro expands, not a wrong answer. Pinned in Task 6.

---

### Task 1: Backward rule syntax checks

**Files:**
- Modify: `src/Rule_DSL.jl` (`@rule`, near the arrow handling)
- Test: `test/runtests.jl` (`"Rule DSL"` testset, the `expansion_error` loop)

**Interfaces:**
- Produces: a backward rule has exactly one goal clause, `rule.preconditions[1]`, with `goal == true`, no existential, no assertion variable and no constraints.

- [ ] **Step 1: Write the failing tests.** Each of these must make `expansion_error(rule) isa ArgumentError`:
  - two goal clauses: `p(_x)` and `q(_x)`, then `<=`, `r(_x)`
  - `no(p(_x)) <= r(_x)`
  - `_f = p(_x) <= r(_x)`
  - `p(_x > 1) <= r(_x)`

  Also add this check: `@rule (b, rules) begin p(_x) <= r(_x) => nothing end` gives `rules.rules[end].direction === :backward` and `rules.rules[end].preconditions[1].goal`.
- [ ] **Step 2: Run** `julia --project -e 'using Pkg; Pkg.test()'`. Expected: the four new cases FAIL.
- [ ] **Step 3: Implement.** In `@rule`, after parsing the clauses, throw `ArgumentError` with these messages:
  - "A backward rule must have exactly one goal before <=, given $n"
  - "A goal cannot be existential, bind a variable to its fact, or have constraints: $clause"
- [ ] **Step 4: Run the tests.** Expected: all PASS, 728 + 5.
- [ ] **Step 5: Commit** "Check the form of backward rules".

### Task 2: Unifying a rule's goal with a posted goal

**Files:**
- Modify: `src/Unify.jl`
- Test: `test/runtests.jl` (`"Unify"` testset)

**Interfaces:**
- Produces:
  - `unify_goal(head::Pattern, goal::Pattern)::Union{Bindings, Nothing}`: the bindings of the head's variables that make the two patterns agree.
    - Head constant against goal constant: they must be equal by `samevalue`.
    - Head variable against goal constant: bind it, consistently if the variable repeats.
    - Anything against a goal variable or wildcard: no binding.
    - Positional against field patterns: `nothing`. Fields are compared by name. A field the goal lacks is no constraint.
  - `substitute(pattern::Pattern, bindings::Bindings)::Pattern`: replaces each variable that `bindings` binds with its value, and keeps the others.
  - `canonical_goal(pattern::Pattern)::Pattern`: renames the variables, in order of first appearance, to `:_g1`, `:_g2`, ..., so goals the same up to variable names compare equal.
  - `isground(pattern::Pattern)::Bool`: no variables or wildcards.

- [ ] **Step 1: Write the failing tests.**
  - `unify_goal(Pattern(:bad_mood, (:_name,)), Pattern(:bad_mood, (:alison,)))` gives `_name => :alison`.
  - `unify_goal(Pattern(:bad_mood, (:_name,)), Pattern(:bad_mood, (:_who,)))` gives `null_bindings`.
  - `unify_goal(Pattern(:lecturing, (:alison,)), Pattern(:lecturing, (:bob,)))` gives `nothing`.
  - `unify_goal(Pattern(:p, (:_x, :_x)), Pattern(:p, (1, 2)))` gives `nothing`.
  - `substitute(Pattern(:q, (:_x, :_y)), bind(:_x => 1)) == Pattern(:q, (1, :_y))`.
  - `canonical_goal(Pattern(:a, (:_y, :b, :_y))) == canonical_goal(Pattern(:a, (:_z, :b, :_z))) == Pattern(:a, (:_g1, :b, :_g1))`.
  - `isground(Pattern(:a, (1,)))` and `!isground(Pattern(:a, (:_x,)))`.
  - Each of these also for field patterns.
- [ ] **Step 2: Run.** Expected: FAIL, `UndefVarError`.
- [ ] **Step 3: Implement the four functions** in `src/Unify.jl`, reusing `samevalue` and `argument_kinds`.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** "Unify a rule's goal with a posted goal".

### Task 3: Goal match nodes, the goal table, and activating backward rules

**Files:**
- Modify: `src/Inference.jl` (`Inference` fields and docstring), `src/Control.jl` (`get_match_node`, `activate_rule`, `activate`)
- Test: `test/runtests.jl` (`"Engine"` testset)

**Interfaces:**
- Consumes: `canonical_goal` (Task 2).
- Produces new `Inference` fields, initialized empty:
  - `goal_index::Dict{Symbol, Vector{MatchNode}}`: goal match nodes by predicate.
  - `goals::OrderedDict{Pattern, Assertion}`: posted goals, keyed by `canonical_goal`. The value holds the goal as `Assertion(seq, Fact(goal.predicate, goal.arguments))`, with `seq` negative: -1, -2, and so on.
  - `next_goal_seq::Int64`, starting at -1.
  - `pending_goals::Vector{Pattern}`.
  - `backward_agenda`, of the same type as `agenda`.
  - `running::Bool`, false.
- Goal match nodes are only in `goal_index`, never in `match_index`, so facts never reach them: `assert` and `remove_assertion` stay as they are.

- [ ] **Step 1: Write the failing tests.**
  - `activate` of a ruleset with the Simple Goal Test rules no longer throws.
  - `haskey(inference.goal_index, :bad_mood)`.
  - No `match_index` entry has a goal precondition.
  - `graph_network` writes a `house` node and a `hexagon` node.
  - Delete the existing test that expects `activate` to throw for a backward rule.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
  - `get_match_node` uses `goal_index` for goal preconditions.
  - `activate_rule` fills a new goal match node from the goals already in `inference.goals`, by the Task 4 matching, rather than from working memory.
  - `activate` drops the refusal, and its docstring says backward rules are supported.
- [ ] **Step 4: Run.** Expected: PASS, with the old forward tests unchanged.
- [ ] **Step 5: Commit** "Activate backward rules, with their own goal match nodes".

### Task 4: Posting goals, implicitly and at safe points

**Files:**
- Modify: `src/Control.jl`: `propagate_match(left, ::JoinNode, ::BindingJoinNode)` and `(…, ::ExistentialJoinNode)`, the filling of a new join node in `activate_rule`, `assert(::Assertion)`, `activate`, and `start_inference`.
- Test: `test/runtests.jl` (`"Engine"` testset)

**Interfaces:**
- Consumes: Task 2 and Task 3.
- Produces:
  - `post_goal!(pattern::Pattern)`: appends to `pending_goals`.
  - `request_goal!(left_match::Match, join_node::JoinNode)`: if `goal_index` has the right match node's predicate, and that node isn't a goal node, posts `substitute(right_pattern, left_match.bindings)`.
  - `send_goals!(inference::Inference)`: for each pending goal whose `canonical_goal` isn't in `goals`, records it, traces `+++ goal: <pattern>`, and, for each goal match node where `unify_goal(node_pattern, goal)` isn't `nothing`, propagates `Match((goal_assertion,), bindings)` from that node, as `match_assertion` does for a fact. Then it clears the queue, and repeats until it's empty.

**Calls and safe points:**
- Call `request_goal!` wherever a left match reaches a join node, including when a new join node is filled.
- When a backward rule is activated, request goals for the left matches already waiting at join nodes whose right predicate is the rule's goal predicate. Those join nodes are the successors of `match_index[predicate]` nodes.
- `send_goals!` is called at the safe points:
  - in `assert(::Assertion)`, after the constraint check passes. On a constraint error, `pending_goals` is cleared instead, which undoes the goals as the spec requires.
  - at the end of `activate`.
  - after the initial empty match in `start_inference`.
- A constraint error while goals are being sent is handled as in `activate`: taken to be false, then thrown as `ConstraintError("while posting goals", …)`.

- [ ] **Step 1: Write the failing tests.**
  - With the Simple Goal Test rules plus a forward rule `bad_mood(_who) => push!(seen, _who)`: after `activate`, `start_inference(iterations=0)` and tracing, the trace contains `+++ goal: bad_mood(_who)`.
  - The goal table holds that goal, and the subgoals `overworked`, `slept_badly`, `lecturing` and `marking_practicals` for alison, and `month` is never a goal.
  - Posting the same goal under other variable names leaves `length(inference.goals)` unchanged.
  - A recursive `ancestor` ruleset's goal table stays finite: activation returns.
  - A failing assertion, such as a constraint throwing on `n(foo)`, leaves `inference.goals` as it was.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** as described above.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** "Post goals for provable preconditions".

### Task 5: Running backward rules first

**Files:**
- Modify: `src/Control.jl` (`agenda_add!`, `agenda_remove!`, `undo_agenda_changes!`, `start_inference`, `remove_assertion`)
- Test: `test/runtests.jl` (`"Engine"` testset)

**Interfaces:**
- Produces:
  - `agenda_for(inference::Inference, rule::Rule)`: `backward_agenda` for backward rules, `agenda` otherwise. All agenda code uses it.
  - `run_instance!(inference::Inference, rule_instance::RuleInstance)`: the body of the main loop, shared with `check`.
    - It removes the instance's match from its rule node and agenda.
    - For a backward rule, it asserts `substitute(goal_pattern, bindings)` as a `Fact`. If that isn't `isground`, it traces `--- skip <instance>: <first unbound variable> is unbound` and doesn't run the action.
    - Then it runs the action, if any.
  - `start_inference` sets `running` while its loop runs. Each cycle takes from `backward_agenda` while it has instances, then from `agenda`.

**Re-proving (Review Focus 1):**
- A backward rule node keeps the matches of its instances that have run, in `spent::Dict{Fact, Vector{Match}}` on the `RuleNode`, keyed by the fact each proved.
- When `remove_assertion` removes a fact that a spent match proved, those matches go back on the agenda, as new instances.

- [ ] **Step 1: Write the failing tests.**
  - Simple Goal Test, with the forward rule `bad_mood(_who) => push!(seen, _who)`: after `start_inference()`, `seen == [:alison]`, and `wm()` holds `overworked(alison)`, `lecturing(alison)`, `marking_practicals(alison)` and `bad_mood(alison)`.
  - A forward rule `p(_x)`, `no(bad_mood(_x))` with `priority = 10`, under each of `:depth`, `:breadth`, `:order` and `:random`, never fires for alison.
  - A backward rule with `=> push!(log, _name)` asserts its fact before the action runs: the action sees the fact in working memory.
  - A backward rule whose goal variable stays unbound traces `--- skip ` and asserts nothing.
  - Re-proving: `@check g(a)` proves it, `retract` it, then `@check g(a)` gives `[null_bindings]`. Write this test in Task 6, as it needs `check`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS, with the old tests unchanged, since a forward-only inference never fills `backward_agenda`.
- [ ] **Step 5: Commit** "Run backward rules first, asserting what they prove".

### Task 6: The `@check` query

**Files:**
- Modify: `src/Control.jl` (near `@posit`), `src/Retiform.jl` (export `check`, `@check`)
- Test: `test/runtests.jl` (new `"Backward chaining"` testset after `"Engine fields"`)

**Interfaces:**
- Consumes: Tasks 2 to 5.
- Produces:
  - `check(pattern::Pattern, inference::Inference=active_inference())::Vector{Bindings}`.
    1. Throw `ArgumentError("@check can't be used inside a rule action")` if `inference.running`.
    2. Start the inference if it hasn't started, as `start_inference` does first.
    3. `post_goal!(pattern)`, then `send_goals!`.
    4. `run_instance!` from `backward_agenda` until it's empty.
    5. Return `unique` of the non-`nothing` results of `unify(pattern, assertion.fact)` over `working_memory`, in seq order.
  - `@check <pattern>` parses the pattern with `parse_pattern`, and throws `ArgumentError` at expansion for constraints or an existential.

- [ ] **Step 1: Write the failing tests** in the new testset.
  - `@check bad_mood(alison) == [null_bindings]`, and the same again.
  - `@check bad_mood(_who) == [bind(:_who => :alison)]`.
  - `@check bad_mood(bob) == []`.
  - `@check weather(cold)` is proved, and `economy(bad)` too.
  - After `@check bad_mood(_who)`, `@posit slept_badly(bob)`, then `start_inference()`: `bad_mood(bob)` is in working memory.
  - `@check` inside a rule action throws `ArgumentError`.
  - `@check` before `start_inference` works.
  - A recursive `ancestor` ruleset over the docs' parents facts: `@check ancestor(steven, _a)` terminates with one entry per distinct ancestor.
  - Review Focus 1: re-proving after `retract`.
  - Review Focus 2: `@check p(_x, _x)` over `p(1, 1)` and `p(1, 2)` gives `[bind(:_x => 1)]`.
  - Review Focus 3: with `@template rules person(name, age=0)`, `@check person(name=_n)` returns each name.
  - Review Focus 5: `expansion_error(:(@check p(_x > 1)))` and `expansion_error(:(@check no(p(_x))))` are `ArgumentError`s.
- [ ] **Step 2: Run.** Expected: FAIL, `UndefVarError`.
- [ ] **Step 3: Implement** `check` and `@check`, and export them, with docstrings, so that the docs build's `checkdocs = :exports` passes.
- [ ] **Step 4: Run** the tests, then `julia --project=docs docs/make.jl`. Expected: PASS, with no missing docstrings.
- [ ] **Step 5: Commit** "Add the @check query".

### Task 7: The consistency check with backward rules

**Files:**
- Test: `test/runtests.jl` (`"Consistency"` testset)

- [ ] **Step 1: Add the rules.** Add to `consistency_rules()` a backward rule `g(_x) <= p(_x), q(_x, _)`, and a forward rule `p(_x), any(g(_x)) => nothing`. The random trials then exercise posting, proving and re-proving.
  - Compare only what doesn't depend on history. The scratch inference gets the same final facts, and the comparison skips facts the backward rule proved and the goal table.
  - Keep the existing network and agenda invariants, extended to `backward_agenda` and goal match nodes.
- [ ] **Step 2: Run.** Expected: PASS. If it fails, the failure is a real bug for Tasks 3 to 5; fix it there.
- [ ] **Step 3: Commit** "Check consistency with backward rules".

### Task 8: The example and the documentation

**Files:**
- Modify:
  - `examples/Simple_Goal_Test.jl`: the user's `@check` version, with tabs replaced and the result printed as `isempty(result) ? "false" : "true"`.
  - `test/runtests.jl`: a new `"Simple Goal Test example"` testset, run like `"Fizz Buzz example"`, checking for `bad_mood(alison) = true`.
  - `docs/src/language.md`: a "Backward rules" section with the rule form, `@check` and its results, goals lasting, backward rules first, the trace lines, and a "Limitations" update.
  - `docs/src/examples.md`: a Simple Goal Test section.
  - `docs/src/internals.md`: goal match nodes, the goal table, safe points, and the backward agenda.
  - `docs/src/api.md`: `check` and `@check` under the inference functions.
  - `README.md` and `docs/src/index.md`: Status "Works" includes backward chaining, and "Not yet implemented" is removed. The README also gets six example programs, an examples table row, Known limitations and the test count.
  - `src/Retiform.jl`: the module docstring's Status and engine list mention `@check`.

- [ ] **Step 1: Write the example's test.** Expected: FAIL until the example is updated.
- [ ] **Step 2: Update the example and the docs.**
- [ ] **Step 3: Run** the tests and `julia --project=docs docs/make.jl`. Expected: PASS and no errors. Then `julia --project examples/Simple_Goal_Test.jl` prints `@check bad_mood(alison) = true`.
- [ ] **Step 4: Commit** "Document backward chaining, and run the Simple Goal Test example". Push, check PR #2's CI and Codecov, and update the PR checklist.
