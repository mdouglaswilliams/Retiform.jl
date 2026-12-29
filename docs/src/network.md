# The Rule Network

When a ruleset is activated, Retiform compiles its rules into a *rule network*, a Rete
network that facts flow through. Each precondition becomes a node that tests facts, and
the nodes are joined until each rule's complete matches reach a node for the rule. Rules
that begin with the same preconditions share nodes. The network remembers the matches it
has found, so asserting or retracting a fact only does the work that the change requires,
instead of matching every rule against all of working memory again.

[`graph_network`](@ref) writes the network of the current inference to a
[GraphViz](https://graphviz.org) file:

```julia
@inference begin
    activate(rules)
    graph_network("rules.dot", title="My Rules")
end
```

GraphViz's `dot` program turns the file into a picture, such as a PNG file named
`rules.dot.png`:

```
dot -Tpng -O rules.dot
```

This page shows the networks of four of the [examples](examples.md) and explains how to
read them. [Internals](@ref) describes how the network works in more detail.

## Reading a graph

Each node is numbered in the order it was created, with a letter for its kind:

| Node | Shape | What it does |
|------|-------|--------------|
| Match node, `M` | box | Tests each fact with its predicate, or one of its subclasses, against the pattern of one precondition, and keeps the facts that match. Its label shows the pattern, with `_v =` in front if the rule binds the fact to a variable, and any match constraints on the lines below. |
| Join node, `J` | oval | Combines each match from the join node before it with each fact from its match node, and keeps the combinations in which variables they share have the same values. Any join constraints are on the lines below. `(no)`, `(any)`, `(all)`, or `(notall)` marks a join node for an existential precondition, with `(no)` for `notany` too. |
| Rule node, `R` | pentagon, pointing down | Receives the complete matches for a rule, and puts a rule instance for each on the agenda. |
| Goal match node, `M` | hexagon | Matches the goals wanted, rather than facts, against the goal of a backward rule. A goal for a superclass of the rule's goal reaches it too. |
| Backward rule node, `R` | pentagon, pointing up | Receives the complete matches for a backward rule, whose instances prove its goal. |

A few things are the same in every graph:

- `J1` is the inference's initial join node. It holds one empty match, and every rule's
  first join node starts from it.
- A rule with no preconditions, such as `initialize`, has its rule node attached directly
  to `J1`, so it matches once when the inference starts.
- A number on an edge is the number of rules whose path through the network uses that
  edge. It is shown only when more than one rule does.
- A constraint that only uses its own precondition's variables is a *match constraint*,
  checked once for each fact in the match node. One that also uses variables bound by
  earlier preconditions is a *join constraint*, checked in the join node.

## Ancestors

The network of `examples/Ancestors.jl`:

![The Ancestors rule network. R1, initialize, is attached directly to J1. R2, print_ancestors, is reached through J2, which joins J1 with M1, _request = request(_name), and J3, which joins J2 with M2, parents(_name, _mother, _father). R3, remove_request, is reached through J4, which joins J1 with M3, _request = request(_).](figures/ancestors.dot.png)

- `initialize` has no preconditions, so `R1` hangs directly from `J1`.
- `print_ancestors` has two preconditions. `J2` joins the empty match from `J1` with each
  `request` fact from `M1`. `J3` joins each of those with the `parents` facts from `M2`,
  keeping only the pairs with the same value of `_name`: a request and that person's
  parents.
- `remove_request` matches any request. Its pattern, `request(_)`, is different from
  `print_ancestors`'s `request(_name)`, so it has a match node of its own, `M3`.

## Fizz Buzz

The network of `examples/Fizzbuzz.jl`:

![The Fizz Buzz rule network. R1, initialize, is attached to J1. J2 joins J1 with M1, _step = step(classify), and the edge from J1 to J2 is labeled 4, for the four rules that share it. From J2, fizz is reached through J3 with M2, number(_n) with the constraint _n % 3 == 0; buzz through J4 with M3, number(_n) with _n % 5 == 0; fizzbuzz through J5 and J6 with M4 and M5, which repeat those two constraints; and number through J7 with M6, number(_n). J8 joins J1 with M7, _step = step(increment), on an edge labeled 2. From J8, increment is reached through J9 with M8, _number = number(_n), and terminate through J10 with M9, _number = number(100).](figures/fizzbuzz.dot.png)

- The four rules of the `classify` step, `fizz`, `buzz`, `fizzbuzz`, and `number`, all
  begin with `_step = step(classify)`. They share `M1` and `J2`, and the `4` on the edge
  into `J2` counts them. The two rules of the `increment` step, `increment` and
  `terminate`, share `M7` and `J8` in the same way.
- `fizz` and `buzz` each test the number with a match constraint, `_n % 3 == 0` in `M2`
  and `_n % 5 == 0` in `M3`.
- `fizzbuzz` has the same two constraints, but its own match nodes, `M4` and `M5`. Each
  constraint is compiled to a function of its own, and a match node with constraints is
  only shared by rules that use the same constraint functions. Its two `number`
  preconditions use the same variable, `_n`, so `J6` only keeps a number that passes both
  tests.
- `terminate`'s pattern, `number(100)`, tests a constant, so `M9` only keeps the
  number 100.

## Towers of Hanoi

The network of `examples/Towers.jl`:

![The Towers of Hanoi rule network. R1, rule_1, is reached through J2, an all join of J1 with M1, ring(_, right). R2, rule_2, is reached through J3, a no join with M2, move(__); J4, a join with M3, ring(_size, _peg) with the match constraint _peg !== :right; and J5, a no join with M4, ring(_size_1, _peg_1) with _peg_1 !== :right, and the join constraint _size_1 > _size. R3 and R4 share J6, which joins J1 with M5, _move = move(_size, _from, _to), on an edge labeled 2. R3, rule_3, continues through J7 with M6, _ring = ring(_size, _from), and two no joins, J8 with M7 and _size_1 < _size, and J9 with M8 and _size_2 < _size. R4, rule_4, continues through J10 with M9, peg(_other), and a join constraint that _other is neither _from nor _to; J11 with M10, ring(_size_1, _peg_1), and two join constraints; and J12, a no join with M11 and two join constraints.](figures/towers.dot.png)

- `rule_1`'s only precondition, `all(ring(_, right))`, is an `all` join node, `J2`. It
  passes on the empty match from `J1` while every ring is on the right peg.
- `rule_2` starts with `no(move(__))`, the `no` join node `J3`, so the rest of the rule
  only matches when there is no goal. `M3`'s constraint, `_peg !== :right`, only uses its
  own variable, so it is a match constraint, tested once for each `ring` fact. In the last
  precondition, `_peg_1 !== :right` is a match constraint of `M4`, but `_size_1 > _size`
  uses `_size` from the precondition before, so it is a join constraint of `J5`.
- `rule_3` and `rule_4` both begin with `_move = move(_size, _from, _to)`, so they share
  `M5` and `J6`.
- In `rule_3`, `J7` joins the goal with the ring to move, on the variables they share,
  `_size` and `_from`. Then two `no` join nodes check that no smaller ring is on either
  peg.
- In `rule_4`, every constraint uses variables from earlier preconditions, so they are all
  join constraints, in `J10`, `J11`, and `J12`.

## Simple Goal Test

The network of `examples/Simple_Goal_Test.jl`, whose rules are all [backward
rules](@ref "Backward rules"):

![The Simple Goal Test rule network. Each of the seven backward rules starts from J1 with a join on a hexagonal goal match node, and ends in an upward-pointing rule node. R1, rule_1, joins M1, the goal overworked(_name), in J2, then M2, lecturing(_name), in J3, and M3, marking_practicals(_name), in J4. R2, rule_2, joins the goal M4, lecturing(alison), in J5 and M5, month(february), in J6. R3, rule_3, joins the goal M6, marking_practicals(_name), in J7 and M5 in J8. R6, rule_6, joins the goal M10, weather(cold), in J12 and M5 in J13. R4, rule_4, and R5, rule_5, share J9, which joins J1 with the goal M7, bad_mood(_name), on an edge labeled 2. R4 continues through J10 with M8, overworked(_name), and R5 through J11 with M9, slept_badly(_name). R7, rule_7, joins the goal M11, economy(bad), in J14 and M12, year(2023), in J15.](figures/simple_goal_test.dot.png)

- Each rule's first join is with a goal match node, a hexagon. A goal match node is passed
  goals rather than facts, so a rule's preconditions only start matching when its goal is
  wanted.
- `overworked(_name)` has two match nodes. `M1` is `rule_1`'s goal, which matches goals.
  `M8` is `rule_4`'s precondition, which matches facts, and is where a goal for
  `overworked` comes from: when `rule_4` has a match up to `J10`, it wants
  `overworked(_name)` proved.
- `rule_4` and `rule_5` have the same goal, `bad_mood(_name)`, so they share `M7` and
  `J9`, and either can prove it.
- `rule_2`, `rule_3`, and `rule_6` all test `month(february)`, so they share `M5`. Their
  goals are different, so the joins before it are not shared.
