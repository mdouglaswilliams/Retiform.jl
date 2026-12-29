#   ____      _   _  __                         _ _   |  Retiform.jl
#  |  _ \ ___| |_(_)/ _| ___  _ __ _ __ ___    (_) |  |  
#  | |_) / _ \ __| | |_ / _ \| '__| '_ ` _ \   | | |  |  M. Douglas Williams
#  |  _ <  __/ |_| |  _| (_) | |  | | | | | |_ | | |  |  and other contributors
#  |_| \_\___|\__|_|_|  \___/|_|  |_| |_| |_(_)/ |_|  |  
#                                            |__/   
# A Hybrid Forward and Backward Chaining Rule-Based Inference Engine and Language in Julia
#
# Licensed under the MIT License. See LICENSE.md file in the project root for full license
# information.

"""
    Retiform

A hybrid forward and backward chaining rule-based inference engine and language in Julia.

You describe a problem as facts and rules. A rule's preconditions are patterns that match
facts, and its action is ordinary Julia code that can add, remove, or replace facts. The
engine compiles the rules into a Rete network, which finds every combination of facts that
satisfies a rule. It puts each one on an agenda, and runs them one at a time until no more
can run.

Backward rules prove facts when they are needed: when a query with [`@check`](@ref) asks
for one, or when another rule's precondition needs it. Forward and backward chaining both
work.

Retiform is a reimplementation in Julia of the
[Racket Inference Collection](https://planet.racket-lang.org/package-source/williams/inference.plt/2/1/planet-docs/inference/index.html).
Julia suits it because macros let it provide the rule language, and its data structures
make an efficient rule network.

# Example
```jldoctest
using Retiform

rules = Ruleset(:family)

@rule (grandparent, rules) begin
    parent(_x, _y)
    parent(_y, _z)
  =>
    println("\$_x is a grandparent of \$_z")
end

@facts (family_facts, rules) begin
    parent(bob, al)
    parent(al, ann)
end

@inference begin
    activate(rules)
    start_inference()
end

# output

bob is a grandparent of ann
```

# The language
- [`Ruleset`](@ref), [`@rule`](@ref), [`@facts`](@ref), [`@template`](@ref), and
  [`@class`](@ref) define rulesets, their rules and initial facts, the fields of facts, and
  the superclasses of predicates.
- Patterns match facts by position or by field, with variables (`_x`), wildcards (`_` and
  `__`), constraints, and the `no`, `notany`, `any`, `all`, and `notall` existential
  patterns.

# The engine
- [`@inference`](@ref) runs code in a new inference environment, or in a given one.
  [`activate`](@ref) adds a ruleset to it, and [`start_inference`](@ref) runs the rules.
- [`@posit`](@ref), [`retract`](@ref), [`@replace`](@ref), and [`@modify`](@ref) change
  working memory, and [`wm`](@ref) prints it.
- [`set_inference_strategy!`](@ref) chooses how the agenda orders rules of the same
  priority, and [`graph_network`](@ref) draws the rule network.
- [`@check`](@ref) proves a pattern with the backward rules, and returns the bindings of
  each answer.
- [`succeed`](@ref), [`fail`](@ref), and [`stop_simulation`](@ref) stop an inference.
"""
module Retiform

using DataStructures: SortedDict
using OrderedCollections: OrderedDict, OrderedSet

export iswildcard, isdunderwildcard, isvariable
export Factoid, Fact, Pattern, isfact, ispattern
export Assertion
export Ruleset, @rule, @facts, @template, @class
export Inference, @inference, current_inference, active_inference
export set_inference_strategy!, wm
export @posit, @replace, @modify, @check, check, null_bindings, retract, activate, start_inference, graph_network
export greet, stop_simulation, succeed, fail, ConstraintError

include("Variable.jl")
include("Factoid.jl")
include("Assertion.jl")
include("Template.jl")
include("Bindings.jl")
include("Counts.jl")
include("Unify.jl")
include("Rule_DSL.jl")
include("Network.jl")
include("Inference.jl")
include("Class.jl")
include("Control.jl")

"Print the Retiform.jl greeting."
function greet()
    printstyled(raw"""
          ____        _      _____             _               _ _ 
         |  _ \ _   _| | ___| ____|_ __   __ _(_)_ __   ___   (_) |
         | |_) | | | | |/ _ \  _| | '_ \ / _` | | '_ \ / _ \  | | |
         |  _ <| |_| | |  __/ |___| | | | (_| | | | | |  __/_ | | |
         |_| \_\\__,_|_|\___|_____|_| |_|\__, |_|_| |_|\___(_)/ |_|
                                         |___/              |__/   

        A Hybrid Rule-Based Inference Engine and Language in Julia
        """, color=:yellow)
    printstyled("Retiform.jl version $(pkgversion(@__MODULE__))\n", color=:yellow)
    printstyled("Julia version $VERSION\n", color=:yellow)
end

"""
    StopSimulation <: Exception

An exception used to signal that the current inference is to stop execution of
its main loop.
"""
struct StopSimulation <: Exception
    status::Union{Nothing, Bool}
end

"""
    stop_simulation(status::Union{Nothing, Bool}=nothing)

Stop execution of the current inference with an optional return status. The
status defaults to nothing.
"""
stop_simulation(status::Union{Nothing, Bool}=nothing) = throw(StopSimulation(status))

"""
    succeed()

Stop execution of the current inference and set the return status to true
to indicate success.
"""
succeed() = throw(StopSimulation(true))

"""
    fail()

Stop execution of the current inference and set the return status to false
to indicate failure.
"""
fail() = throw(StopSimulation(false))

end # module Retiform
