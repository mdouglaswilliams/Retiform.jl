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

Retiform is a reimplementation of the [Racket Inference Collection](https://planet.racket-lang.org/package-source/williams/inference.plt/2/1/planet-docs/inference/index.html)
in the Julia programming language. The PLT Scheme Inference Collection implements an
inference engine that supports both forward-chaining (data-driven) and backward-chaining
(goal-driven) for developing rule-based systems in PLT Scheme. The inference engine:

- Provides an efficient rule-based inference engine.
- Supports forward-chaining for data-driven inferencing.
- Supports backward-chaining for goal-driven inferencing.
- Makes inferences directly on Scheme data - lists, association lists, vectors, and structures.

Julia was chosen because it supports metaprogramming (i.e., macros) -- which are required
to implement Domain Specific Languages (DSLs) and diverse data structure implementations
-- which are required for efficient implementation of the underlying rule network.

The PLT Scheme Inference Collection covers a range of functionality for developing and
executing rule-based systems:

- Inference Environments (Basic)
- Inference Control
- Assertions
- Rule Sets
- Rules
  - Data-Driven (Forward Chaining)
  - Goal-Driven (Backward Chaining)
- Rule Network
- Conflict Resolution Strategy
- Inference Environment (Hierarchical)
  - Import
  - Export
"""
module Retiform

using DataStructures: SortedDict
using OrderedCollections: OrderedDict, OrderedSet

export iswildcard, isdunderwildcard, isvariable
export Factoid, Fact, Pattern, isfact, ispattern
export Assertion
export Ruleset, @rule, @facts, @template
export Inference, @inference, current_inference, active_inference
export set_inference_strategy!, wm
export @posit, @replace, @modify, retract, activate, start_inference, graph_network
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
