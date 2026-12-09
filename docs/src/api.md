# API Reference

Every name that RuleEngine.jl exports, grouped by use.

```@docs
RuleEngine
```

## Rulesets and rules

```@docs
Ruleset
@rule
@facts
@template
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
