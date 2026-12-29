# API Reference

Every name that Retiform.jl exports, grouped by use.

## Rulesets and rules

```@docs
Ruleset
@rule
@facts
@template
@class
```

## Running an inference

```@docs
Inference
@inference
activate
start_inference
set_inference_strategy!
active_inference
current_inference
wm
graph_network
```

## Queries

```@docs
@check
check
null_bindings
```

## Rule actions

```@docs
@posit
@replace
@modify
retract
succeed
fail
stop_simulation
ConstraintError
```

## Facts, patterns, and assertions

```@docs
Factoid
Fact
Pattern
isfact
ispattern
Assertion
Base.getindex(::Fact, ::Symbol)
Base.haskey(::Fact, ::Symbol)
Base.get(::Fact, ::Symbol, ::Any)
```

## Variables and wildcards

```@docs
isvariable
iswildcard
isdunderwildcard
```

## Other

```@docs
greet
```

## Index

```@index
Pages = ["api.md"]
```
