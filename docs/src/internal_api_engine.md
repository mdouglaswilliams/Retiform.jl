# Internal API: Engine

The docstrings of the names that RuleEngine.jl does not export and that run inferences: the
nodes of the Rete network, the inference and its agenda, and asserting, retracting, and
matching. They are for people working on the package itself, and may change at any time.
The [Internals](internals.md) page explains how they fit together, and the
[Internal API: Language](internal_api.md) page has the rest.

```@autodocs
Modules = [RuleEngine]
Public = false
Pages = ["Network.jl", "Inference.jl", "Control.jl"]
```
