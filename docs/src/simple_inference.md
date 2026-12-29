# A Simple Inference Engine

[`simple_inference.jl`](simple_inference.jl) is a proof of concept of forward chaining in Julia, in about
230 lines. It doesn't use Retiform: it defines its own facts, patterns, matching, and rules,
and runs a small ancestors program with them. Retiform grew from the same ideas, and many of
its names, such as `iswildcard`, `isvariable`, `Factoid`, `isfact`, `ispattern`, and
`Bindings`, first appear here.

Run it from the project folder:

```
julia docs/src/simple_inference.jl
```

## How it works

**Facts and patterns.** A fact is a tuple whose first element is a symbol, its predicate,
such as `(:parents, :penelope, :jessica, :jeremy)`. Its other elements are Booleans,
numbers, strings, or symbols. A pattern has the same form, but can also contain the
wildcard `:_`, which matches any value, and variables, which are symbols that start with an
underscore, such as `:_name`. Both are tuples of type `Factoid`, and are shown in the form
`parents(penelope, jessica, jeremy)`.

**Working memory.** Working memory is a vector of facts. `assert` adds a fact unless it is
already there, and prints `==> fact`. `retract` removes one, and prints `<== fact`.

**Unification.** `unify(pattern, fact, bindings)` matches a pattern against a fact. The
predicates and lengths must be the same, and each element of the pattern must match the
element of the fact:

- a wildcard matches anything;
- a variable that is already bound matches only its value, and one that isn't is bound to
  the fact's element;
- a constant matches an equal value of the same kind.

It returns the extended bindings, or `false` if the pattern doesn't match. Bindings are a
`Base.ImmutableDict`, so extending them makes a new set and leaves the old one unchanged.
That lets each way of matching a rule keep its own bindings.

**Matching rules.** `match_facts` matches one pattern against every fact in working memory.
`match_patterns` matches a list of patterns by matching the first one, and then, for each
match, the rest of the list under its bindings. The result is every combination of facts
that satisfies all the patterns, with the bindings of each.

**Rules and the main loop.** A `Rule` has a name, a list of preconditions, which are
patterns, and an action, which is a function. Each time around its loop, `run`:

1. matches every rule against all of working memory, making a `Rule_Instance` for each
   match;
2. stops if there are none;
3. otherwise fires the first one: it stores the instance in the global `rule_instance`, so
   the action can reach the facts it matched, and calls the action with the values of the
   bindings.

## The ancestors program

The program is the same one as `examples/Ancestors.jl`, with two rules:

- `start` has no preconditions. It asks for a name, and asserts a `request` fact for it.
- `print_ancestors` matches a request and that person's `parents` fact. It prints each
  known parent, asserts a request for each one, and retracts the request it has handled.
  An unknown parent is `false`.

Entering `penelope` and then an empty line prints:

```text
==> parents(penelope, jessica, jeremy)
==> parents(jessica, mary_elizabeth, homer)
==> parents(jeremy, jenny, steven)
==> parents(steven, loree, john)
==> parents(loree, false, jason)
==> parents(homer, stephanie, false)
=== Fire start: Base.ImmutableDict{Symbol, Any}()
Please enter the first name of a
person whose ancestors you would
like to find:
==> request(penelope)
=== Fire print_ancestors: Base.ImmutableDict{Symbol, Any}(:_father => :jeremy, :_mother => :jessica, :_name => :penelope)
jessica is an ancestor via penelope
==> request(jessica)
jeremy is an ancestor via penelope
==> request(jeremy)
<== request(penelope)
...
=== Fire print_ancestors: Base.ImmutableDict{Symbol, Any}(:_father => :jason, :_mother => false, :_name => :loree)
jason is an ancestor via loree
==> request(jason)
<== request(loree)
=== Fire start: Base.ImmutableDict{Symbol, Any}()
Please enter the first name of a
person whose ancestors you would
like to find:
```

## Compared with Retiform

The proof of concept is short because it leaves out what makes an engine efficient and
convenient to use. Retiform does these things differently:

| | The proof of concept | Retiform |
|---|---|---|
| Matching | Matches every rule against all of working memory on every cycle | Keeps partial matches in a Rete network, and only updates them when a fact is asserted or retracted |
| Choosing a rule | Fires the first match it finds, in the order of the rules and of working memory | An agenda ordered by priority and by one of six strategies |
| Firing a match again | Doesn't remember what has fired, so a match fires again for as long as its facts are there | Each rule instance runs only once |
| Rules | Built by hand as `Rule` values, with an action that takes the bindings as positional arguments | Written with `@rule`, with an action that uses the variables by name |
| Preconditions | Patterns only | Also constraints, existentials such as `no` and `all`, binding a fact to a variable, named fields, and class hierarchies of predicates |
| Chaining | Forward only | Forward, and backward rules that prove a goal when it is wanted, with `@check` queries |

Some consequences of the proof of concept's design show in the program:

- Each action has to change working memory, or the same match would fire forever.
  `print_ancestors` retracts the request it handled for this reason.
- `start` has no preconditions, so it matches on every cycle. It only fires when
  `print_ancestors` doesn't match, which is why the program asks for another name when it
  has finished. An empty answer calls `exit()` to end it.
- The action's arguments are the values of the bindings, which a `Base.ImmutableDict` gives
  newest first. So `print_ancestors`'s action takes them as `(father, mother, name)`, the
  reverse of their order in its patterns.
- There is no rule to remove a request for someone whose parents aren't known, such as
  `request(jason)`, so these requests stay in working memory. The Retiform version has a
  low-priority `remove_request` rule to retract them.

## The program

```@eval
using Markdown, Retiform
Markdown.MD(Markdown.Code("julia",
    read(joinpath(pkgdir(Retiform), "docs", "src", "simple_inference.jl"), String)))
```
