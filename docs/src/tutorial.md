# Tutorial

```@meta
DocTestSetup = :(using Retiform)
```

This tutorial builds a small program that keeps a shop's shelves stocked. It introduces
facts, rules, constraints, existential patterns, retraction, tracing, stopping an
inference, and facts with named fields. Each step can be typed into the Julia REPL after `using Retiform`.

## Facts and a first rule

A **ruleset** holds rules and the facts to start with:

```jldoctest tutorial
julia> shop = Ruleset();
```

A **fact** has a predicate and arguments. `stock(apples, 3)` says the shop has 3 apples.
`@facts` adds facts to a ruleset; they are asserted when the ruleset is activated:

```jldoctest tutorial
julia> @facts (inventory, shop) begin
           stock(apples, 3)
           stock(pears, 12)
       end;
```

A **rule** has preconditions, which are patterns that match facts, and an action, which
runs once for each combination of facts that matches them. This rule orders 10 more of any
item that is running low:

```jldoctest tutorial
julia> @rule (reorder, shop) begin
           stock(_item, _count < 5)
           =>
           @posit order(_item, 10)
       end;
```

- `_item` and `_count` are **variables**: names that start with an underscore. A variable
  matches any value, and the action can use it.
- `_count < 5` is a **constraint**: the precondition only matches if it is true.
- `@posit` asserts a new fact. In it, `_item` is replaced by its value, and a plain symbol
  such as `order` is taken literally.

To run the rules, create an **inference** with `@inference`, activate the ruleset in it,
and start it. `wm()` prints the working memory, which holds the facts:

```jldoctest tutorial
julia> @inference begin
           activate(shop)
           start_inference()
           wm()
       end
Working Memory: 3 entries
  f-1: stock(apples, 3)
  f-2: stock(pears, 12)
  f-3: order(apples, 10)
```

Only the apples were low, so only they were ordered. Each fact is numbered in the order it
was asserted.

## Changing facts

When an order arrives, its amount should be added to the stock and the order removed. To
change a fact, a rule binds it to a variable with `=`:

```julia
@rule (receive, shop) begin
    _order = order(_item, _amount)
    _stock = stock(_item, _count)
    =>
    retract(_order)
    @replace(_stock, stock(_item, $(_count + _amount)))
end
```

- `_order` is bound to the order fact, and `retract` removes it.
- `@replace` removes the old stock fact and asserts a new one. `$(...)` inserts the value
  of a Julia expression.
- `_item` appears in both preconditions, so they only match facts about the same item.

There is a problem, though. The `reorder` rule orders apples whenever there are fewer than
5 in stock, even if an order is already on its way. The `no` existential fixes this. A
precondition `no(<pattern>)` holds when no fact matches the pattern. Here `_` is a
**wildcard**, which matches any one argument.

Here is the whole ruleset again, with both rules and the improved `reorder`:

```jldoctest tutorial
julia> shop = Ruleset();

julia> @facts (inventory, shop) begin
           stock(apples, 3)
           stock(pears, 12)
       end;

julia> @rule (reorder, shop) begin
           stock(_item, _count < 5)
           no(order(_item, _))
           =>
           @posit order(_item, 10)
       end;

julia> @rule (receive, shop) begin
           _order = order(_item, _amount)
           _stock = stock(_item, _count)
           =>
           retract(_order)
           @replace(_stock, stock(_item, $(_count + _amount)))
       end;
```

## Tracing

Setting an inference's `trace` field to `true` prints each fact as it is asserted (`>>>`)
or retracted (`<<<`), each rule instance as it is added to the agenda (`==>`) or removed
from it (`<==`), and each rule as it runs:

```jldoctest tutorial
julia> @inference begin
           active_inference().trace = true
           activate(shop)
           start_inference()
           wm()
       end
>>> f-1: stock(apples, 3)
>>> f-2: stock(pears, 12)
--- Start Inference ---
==> reorder(0:1): ([f-1], {_item=>apples(Symbol), _count=>3(Int64)})
--- 1: reorder ---
<== reorder(0:1): ([f-1], {_item=>apples(Symbol), _count=>3(Int64)})
>>> f-3: order(apples, 10)
==> receive(0:2): ([f-1, f-3], {_stock=>f-1(Assertion), _count=>3(Int64), _order=>f-3(Assertion), _item=>apples(Symbol), _amount=>10(Int64)})
--- 2: receive ---
<== receive(0:2): ([f-1, f-3], {_stock=>f-1(Assertion), _count=>3(Int64), _order=>f-3(Assertion), _item=>apples(Symbol), _amount=>10(Int64)})
<<< f-3: order(apples, 10)
==> reorder(0:3): ([f-1], {_item=>apples(Symbol), _count=>3(Int64)})
<<< f-1: stock(apples, 3)
<== reorder(0:3): ([f-1], {_item=>apples(Symbol), _count=>3(Int64)})
>>> f-4: stock(apples, 13)
Working Memory: 2 entries
  f-2: stock(pears, 12)
  f-4: stock(apples, 13)
```

The trace shows the engine at work. When `receive` retracts the order, `reorder` matches
the apples again, because there is no longer an order for them. But `receive` then retracts
the old stock fact, so that rule instance is removed from the agenda before it can run.

## Adding facts as you go

An inference can be kept in a variable, and run again after more facts are added:

```jldoctest tutorial
julia> inference = Inference();

julia> @inference inference begin
           activate(shop)
           start_inference()
       end

julia> @inference inference begin
           @posit stock(plums, 1)
           start_inference()
           wm()
       end
Working Memory: 3 entries
  f-2: stock(pears, 12)
  f-4: stock(apples, 13)
  f-7: stock(plums, 11)
```

## Stopping

A rule's action can stop the inference with `succeed()`, `fail()`, or `stop_simulation()`.
`start_inference` then returns `true`, `false`, or `nothing`. A higher **priority** makes a
rule run before others; the default is 0.

```jldoctest tutorial
julia> @rule (sold_out, shop, priority = 10) begin
           stock(_item, 0)
           =>
           println("Sold out of ", _item)
           fail()
       end;

julia> @inference begin
           activate(shop)
           @posit stock(figs, 0)
           start_inference()
       end
Sold out of figs
false
```

## Named fields

A fact can name its arguments instead of relying on their order: `item(name=apples,
stock=3)` is a fact with **fields**. A **template** declares the fields of a predicate, and
gives defaults to the ones a fact may leave out. It also catches a misspelled field, which
would otherwise just match nothing:

```jldoctest tutorial
julia> catalog = Ruleset();

julia> @template catalog item(name, stock, price=1);

julia> @facts (items, catalog) begin
           item(name=apples, stock=3)
           item(name=pears, stock=12, price=2)
       end;
```

A pattern with fields matches a fact that has those fields, in any order, and ignores the
others. `@modify` changes some fields of the fact bound to a variable, and `_i[:price]`
reads one field without binding a variable to it:

```jldoctest tutorial
julia> @rule (restock, catalog) begin
           _i = item(name=_n, stock=_s < 5)
           =>
           println("Restocking ", _n, " at ", _i[:price], " each")
           @modify _i stock=$(_s + 10)
       end;

julia> @inference begin
           activate(catalog)
           start_inference()
           wm()
       end
Restocking apples at 1 each
Working Memory: 2 entries
  f-2: item(name=pears, price=2, stock=12)
  f-3: item(name=apples, price=1, stock=13)
```

The apples were given the default price of 1. Fields are always shown sorted by name.

## Next steps

- [The Rule Language](@ref) describes everything a rule can contain.
- [Examples](@ref) walks through eight larger programs.
