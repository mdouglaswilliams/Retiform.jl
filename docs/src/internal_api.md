# Internal API: Language

The docstrings of the names that Retiform.jl does not export and that define the rule
language: variables, facts and patterns, assertions, templates, classes, bindings and
matches, unification, and parsing rules. They are for people working on the package itself, and may
change at any time. The [Internals](internals.md) page explains how they fit together, and
the [Internal API: Engine](internal_api_engine.md) page has the rest.

```@autodocs
Modules = [Retiform]
Public = false
Pages = ["Variable.jl", "Factoid.jl", "Assertion.jl", "Template.jl", "Bindings.jl", "Counts.jl",
         "Unify.jl", "Rule_DSL.jl", "Class.jl", "Retiform.jl"]
Filter = t -> !(t isa Function && parentmodule(t) === Base)
```

The methods of `getindex`, `haskey`, and `get` for facts are on the [API](api.md) page.
