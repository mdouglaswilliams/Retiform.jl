# The Rule Language

```@meta
DocTestSetup = :(using Retiform)
```

## Facts

A fact has a predicate and a list of arguments, such as `ring(3, left)`. It is written
like a function call, but is never called.

- The predicate is a symbol.
- An argument is a number, string, symbol, `Bool`, or `nothing`, which means "no value".

Inside the rule language, a plain name such as `left` is a symbol. In Julia code, a fact is
a [`Fact`](@ref):

```jldoctest
julia> Fact(:ring, (3, :left))
ring(3, left)
```

Two facts are equal if their predicates and arguments are equal. Numbers compare by value,
so `p(1)` and `p(1.0)` are the same fact, but `true` and `1` are different.

### Fields

Instead of positional arguments, a fact can have named fields, such as
`person(name=bob, age=42)`. Its fields are kept as a named tuple, sorted by name, so the
order in which they are written does not matter:

```jldoctest
julia> Fact(:person, (name=:bob, age=42))
person(age=42, name=bob)

julia> Fact(:person, (name=:bob, age=42)) == Fact(:person, (age=42, name=:bob))
true
```

Fields can also follow a semicolon, as in `person(; name=bob)`. A fact has either
positional arguments or fields, never both, and a fact with fields is never equal to one
with positional arguments. Field names can't be `_`, `__`, or variables.

### Initial facts

`@facts` adds facts to a ruleset, to be asserted when it is activated:

```julia
@facts (<name>, <ruleset>) begin
    <fact>...
end
```

The name is not used yet. In a fact, `_` or `nothing` stands for the value `nothing`, as in
`parents(loree, _, jason)`.

## Patterns

A pattern looks like a fact, but its arguments can also be:

| Argument | Matches |
|----------|---------|
| a constant, such as `3` or `left` | that value |
| `nothing` | the value `nothing`, not the symbol `:nothing` |
| a variable, such as `_x` | any value, which it binds |
| `_` | any one value, without binding it |
| `__` | one or more values at the end of the fact, without binding them |

A variable is a name that is an underscore followed by an identifier, such as `_x` or
`_size_1`. If a variable appears more than once in a rule, every place must have the same
value.

A pattern only matches a fact with the same predicate, or one of its
[subclasses](language.md#Classes), and the same number of arguments, unless it ends with `__`.
`__` can only be the last argument: `@rule` throws an `ArgumentError` for a pattern such
as `p(__, 1)`.

### Fields

A pattern with fields, such as `person(name=_n, age=_a)`, matches a fact with fields that
has every field the pattern names, in any order. The fact may have other fields, which are
ignored, so there is no need for `__`. Each field's value is matched as an argument would
be, and can have a constraint, as in `person(name=_n, age=_a >= 18)`.

A field that the pattern names must be in the fact, even if its value in the pattern is
`_`. So `person(name=_n, city=_)` matches only people with a `city` field, and
`no(person(name=_n, city=_))` tests that there isn't one. A field whose value is `nothing`
is still a field.

A pattern with fields never matches a fact with positional arguments, nor the reverse.

## Templates

Facts with fields don't have to declare them, so a misspelled field, as in
`person(nmae=_n)`, would match nothing without any error. A template declares the fields
of the facts with a predicate, and which have defaults:

```julia
@template <ruleset> <predicate>(<field>, <field>=<default>...)
```

For example, `@template rules person(name, age, city=nothing)`. The fields and defaults
are not evaluated: defaults are constants written as in `@facts`, so `_` or `nothing`
stands for `nothing`.

When the ruleset is activated, its templates apply to the facts asserted from then on,
including its initial facts:

- A fact is given the defaults for the fields it leaves out, so `@posit person(name=al,
  age=17)` asserts `person(age=17, city=nothing, name=al)`.
- A fact with positional arguments, a field the template doesn't have, or no value for a
  field without a default is an `ArgumentError`. `@replace` and `@modify` check the new
  fact before they retract the old one, so an error leaves it in working memory.

`activate` also checks that the templates fit what is already there. It throws an
`ArgumentError`, and changes nothing, if:

- a pattern with the predicate, in a rule of the ruleset or one already active, has
  positional arguments or a field that isn't in the template;
- an initial fact of the ruleset doesn't fit the template;
- a fact already in working memory with the predicate doesn't have every field of the
  template;
- another activated ruleset has a different template for the predicate.

## Classes

A class hierarchy of predicates lets a rule written for a general predicate match the facts
of more specific ones. `@class` declares the direct superclasses of a predicate:

```julia
@class <ruleset> <predicate> (<superclass>, ...)
```

For example, mothers and fathers are parents, and parents are ancestors:

```julia
@class rules ancestor ()         # no superclass, which is optional
@class rules parent (ancestor)
@class rules mother (parent)
@class rules father (parent)
```

When the ruleset is activated:

- A fact matches the patterns of every superclass of its predicate, through any number of
  steps, as well as those of its own. `father(doug, milton)` matches `parent(_name,
  _parent)` and `ancestor(_parent, _ancestor)`, and a rule that matches it sees the
  `father` fact, so `_f = parent(_c, _p)` binds `_f` to it. The fact must still fit the
  pattern: have its number of arguments, or the fields it names. [`@check`](@ref) answers
  come from the facts of the subclasses too.
- A goal reaches the backward rules of every subclass of its predicate, as well as those of
  its own. A goal for `ancestor(doug, _a)` is proved by a backward rule for `father(_c,
  _f)`, as the `father` fact it proves matches the goal. A goal for `father` is not proved
  by a backward rule for `parent`, which could prove a `mother` fact.
- A predicate can have several superclasses. Through a diamond, as when `father` is a
  `parent` and a `male` and both are `ancestor`s, a fact matches each pattern once.

The names are not evaluated. Declarations add up: a second `@class` for a predicate, in the
same ruleset or another, adds to its superclasses. A ruleset with classes can be activated
after facts have been asserted, and the facts in working memory and the goals posted are
then matched against the rules of the classes they have joined. `activate` throws an
`ArgumentError`, and changes nothing, if a class would be its own superclass.

Templates are not inherited: each predicate has its own template, or none.

## Constraints

An argument can carry a constraint, which must be true for the pattern to match:

| Form | Example | Meaning |
|------|---------|---------|
| a comparison | `_x > 3`, `1 < _x < 5`, `_peg !== :right` | short for the next form |
| `_v:(<expression>)` | `_n:(_n % 3 == 0)` | `_v` matches if the Boolean expression is true |

A constraint can use variables bound by earlier preconditions of the same rule, such as
`ring(_size_1 < _size, _from)`. It can't use a variable bound by a later precondition, or
by an earlier existential pattern such as `no` or `all`: `@rule` throws an `ArgumentError`
if it does. Inside a
constraint, a symbol must be quoted, as in
`:right`, since the constraint is ordinary Julia code.

A constraint that only uses its own precondition's variables is checked once for each fact.
One that uses earlier variables is checked when the preconditions are joined.

A constraint must return `true` or `false`. If it throws an error instead, as `_n % 3`
does when `_n` is a symbol, the engine takes it to be false and finishes what it was
doing. It then throws a [`ConstraintError`](@ref) that holds the original error. If the
engine was asserting a fact, it undoes the assertion first, so working memory and the
agenda are as they were.

## Rules

```julia
@rule (<name>, <ruleset> [, <pragma> = <value>...]) begin
    <precondition>...
  =>
    <action>...
end
```

The name is a symbol, and the ruleset is evaluated. The only pragma used so far is
`priority`, an integer that defaults to 0.

A rule with no preconditions runs once when the inference starts.

Defining a rule again with the same name in the same ruleset replaces it, and the new
definition keeps the old one's place in the `:order` strategy. A ruleset that is already
active is not changed: activate it again in a new inference to use the new definition.

### Preconditions

| Precondition | Holds when |
|--------------|------------|
| `<pattern>` | some fact matches the pattern |
| `_v = <pattern>` | some fact matches the pattern; `_v` is bound to it, so the action can retract or replace it |
| `no(<pattern>)` | no fact matches the pattern |
| `notany(<pattern>)` | no fact matches the pattern, as for `no` |
| `any(<pattern>)` | at least one fact matches the pattern |
| `all(<pattern>)` | every fact with the pattern's predicate, or one of its subclasses, matches it |
| `notall(<pattern>)` | at least one fact with the pattern's predicate, or one of its subclasses, does not match it |

A rule matches each combination of facts that satisfies all its preconditions at once, and
runs once for each such combination.

`no`, `notany`, `any`, `all`, and `notall` are the existential patterns. Their variables
are only visible within the pattern, and they bind no fact, so a rule matches once for
them, however many facts match. Variables bound by earlier preconditions keep their values
in them, so in

```julia
stock(_item, _count < 5)
no(order(_item, _))
```

the `no` precondition holds when there is no order for that particular item, and
`any(order(_item, _))` would hold when there is at least one. As these names mark
existentials, no precondition can match a fact whose predicate is one of them.

### Actions

The action is ordinary Julia code, evaluated in the module where the rule is defined. It
can use all the variables bound by the rule's preconditions, and these calls:

| Call | Effect |
|------|--------|
| [`@posit p(...)`](@ref @posit) | Assert a fact, and return its [`Assertion`](@ref). |
| [`retract(_v)`](@ref retract) | Retract the fact bound to `_v`. |
| [`@replace(_v, p(...))`](@ref @replace) | Retract the fact bound to `_v` and assert another. |
| [`@modify _v name=value...`](@ref @modify) | Retract the fact with fields bound to `_v` and assert a copy with those fields changed or added. |
| [`succeed()`](@ref succeed) | Stop the inference, which returns `true`. |
| [`fail()`](@ref fail) | Stop the inference, which returns `false`. |
| [`stop_simulation()`](@ref stop_simulation) | Stop the inference, which returns `nothing`. |

In `@posit`, `@replace`, and `@modify`, the arguments of the fact are:

| Argument | Becomes |
|----------|---------|
| a variable such as `_x` | its value |
| `_` or `nothing` | `nothing` |
| a plain name such as `left` | the symbol `:left` |
| `$(<expression>)` | the value of the expression |
| anything else, such as `3` or `"text"` | its value |

The values of fields are the same, as in `@posit person(name=_n, age=$(_a + 1))` or
`@modify _p age=$(_a + 1) city="York"`.

An action can read the fields of a fact bound to a variable, without binding a variable to
each one: `_v[:age]` is the value of its `age` field, `haskey(_v, :city)` tells whether it
has a `city` field, and `get(_v, :city, "unknown")` gives a default if not. For a fact with
positional arguments, `_v[1]` is its first argument.

Asserting a fact that is already in working memory does nothing, and returns the existing
assertion.

## Running an inference

An [`Inference`](@ref) holds the working memory, the rule network, and the agenda.
[`@inference`](@ref) makes one the current inference while its body runs:

```julia
@inference begin           # a new inference
    ...
end

@inference inference begin # an existing one
    ...
end
```

Inside it:

| Call | Effect |
|------|--------|
| [`activate(ruleset)`](@ref activate) | Add the ruleset's rules that aren't active yet, and assert its initial facts. |
| [`set_inference_strategy!(s)`](@ref set_inference_strategy!) | Choose how rules of equal priority are ordered. |
| [`start_inference()`](@ref start_inference) | Run rules until none can run or one stops the inference, and return the stop status. |
| [`@check pattern`](@ref @check) | Prove a pattern with the backward rules, and return the bindings of each answer. |
| [`wm()`](@ref wm) | Print the working memory. |
| [`graph_network(file)`](@ref graph_network) | Write the rule network to a GraphViz file. |
| [`active_inference()`](@ref active_inference) | Return the current inference. |

Set `active_inference().trace = true` to print each assertion, retraction, and rule as it
runs.

## The agenda

When a rule matches, a rule instance is put on the agenda. The engine runs one instance at
a time, and its action may add or remove others.

Instances of higher priority run first. Among instances of equal priority, the strategy
decides:

| Strategy | Runs first |
|----------|------------|
| `:depth` | the newest instance (the default) |
| `:breadth` | the oldest instance |
| `:complexity` | the rule with the most specific preconditions |
| `:simplicity` | the rule with the least specific preconditions |
| `:order` | the rule defined first |
| `:random` | an instance chosen at random |

A rule's specificity is the number of its preconditions, plus the operators in its
constraints, plus its distinct variables. A rule instance runs only
once. If one of its facts is retracted before it runs, it is removed from the agenda.

## Backward rules

A backward rule proves a fact, its goal, when something needs it:

```julia
@rule (<name>, <ruleset> [, <pragma> = <value>...]) begin
    <goal>
  <=
    <precondition>...
[ =>
    <action>... ]
end
```

```julia
# Someone is in a bad mood if they are overworked.
@rule (rule_4, ruleset) begin
    bad_mood(_name)
  <=
    overworked(_name)
end
```

The goal is a pattern: it can't be existential, bind a variable to its fact, or have
constraints, and a rule has one goal. The preconditions are as in a forward rule. When the
goal is wanted and the preconditions hold, the rule asserts the goal with its variables
filled in, and then runs its action, if it has one.

A goal is wanted in two ways:

- **A query.** [`@check`](@ref) proves a pattern and returns the bindings of each distinct
  answer, in the order the facts were asserted. A pattern without variables gives
  `[null_bindings]` if it is true, and an empty vector if not.

  ```julia
  @check bad_mood(alison)  # [Bindings()]
  @check bad_mood(_who)    # [{_who => alison}]
  @check bad_mood(bob)     # []
  ```

  A query starts the inference if it hasn't started, and runs backward rules only.
  Forward rules wait for the next [`start_inference`](@ref).
- **A precondition.** When a forward or backward rule has matched up to a precondition
  that a backward rule could prove, the precondition's pattern becomes a goal, with the
  variables matched so far filled in. A precondition that is a goal itself, such as
  `overworked(_name)` above, gives subgoals in the same way. Existential preconditions,
  such as `no(bad_mood(_x))`, post goals too.

Proving the goal asserts it into working memory, so asking again finds the fact. A goal
lasts for the rest of the inference: a fact asserted later that proves it is followed up,
as forward chaining would. A goal that is already wanted, up to the names of its
variables, is not posted again, which is how recursive rules end.

Backward rule instances have an agenda of their own, and all of them run before any
forward instance, whatever their priorities. So a forward rule doesn't act on what isn't
known yet, such as `no(bad_mood(_x))` before `bad_mood` has been proved. The strategy
orders backward instances among themselves, as for forward ones.

A fact a backward rule proved, and that is retracted, stays retracted until it is wanted
again, by a query or by a new match of a rule's preconditions. It is then proved again if
the rule still matches. So a forward rule that retracts a proved fact, or modifies it,
runs once, rather than getting the fact back at once.

If a backward rule's action stops the inference, with [`succeed`](@ref), [`fail`](@ref),
or [`stop_simulation`](@ref), during a query, the query stops and returns the answers so
far.

With the trace on, `+++ g-<number>: <pattern>` shows a goal being posted, and `>>>` the
facts that rules prove. A rule instance shows the goal it proves by its number, as in
`([f-5, g-1], ...)`. `--- skip <instance>: <variable> is unbound` shows a backward instance
that proved nothing, because its goal still had a variable.

## Limitations

- A backward rule whose goal has a variable that no precondition binds proves nothing for
  that variable: its instance is skipped.
- [`@check`](@ref) can't be used inside a rule action, and its pattern is a constant: to
  query a computed value, call [`check`](@ref) with a `Pattern`.
- A constraint in a backward rule that uses a goal variable that the wanted goal leaves
  unbound throws a [`ConstraintError`](@ref).
