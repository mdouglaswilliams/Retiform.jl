#   ____        _      _____             _               _ _   |  Julia Rules Engine
#  |  _ \ _   _| | ___| ____|_ __   __ _(_)_ __   ___   (_) |  |  
#  | |_) | | | | |/ _ \  _| | '_ \ / _` | | '_ \ / _ \  | | |  |  M. Douglas Williams
#  |  _ <| |_| | |  __/ |___| | | | (_| | | | | |  __/_ | | |  |  and other contributors
#  |_| \_\\__,_|_|\___|_____|_| |_|\__, |_|_| |_|\___(_)/ |_|  |  
#                                  |___/              |__/     |  
#
# A Hybrid Forward and Backward Chaining Rule-Based Inference Engine and Language in Julia
#
# Licensed under the MIT License. See LICENSE.md file in the project root for full license
# information.

"""
    RuleEngine

A hybrid forward and backward chaining rule-based inference engine and language in Julia.
"""
module RuleEngine

using DataStructures: SortedDict
using OrderedCollections: OrderedDict, OrderedSet

export iswildcard, isdunderwildcard, isvariable
export Factoid, Fact, Pattern, isfact, ispattern
export Assertion
export Ruleset, @rule, @facts
export Inference, @inference, current_inference, active_inference
export set_inference_strategy!, wm
export @posit, @replace, retract, activate, start_inference, graph_network
export greet, stop_simulation, succeed, fail, ConstraintError

include("Variable.jl")
include("Factoid.jl")
include("Assertion.jl")
include("Bindings.jl")
include("Counts.jl")
include("Unify.jl")
include("Rule_DSL.jl")
include("Network.jl")
include("Inference.jl")
include("Control.jl")

"Print the RuleEngine.jl greeting."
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
    printstyled("RuleEngine.jl version $(pkgversion(@__MODULE__))\n", color=:yellow)
    printstyled("Julia version $VERSION\n", color=:yellow)
end

"""
     StopSimulation <: Exception

An exception used to signal that the current simulation is to stop execution of
its main loop.
"""
struct StopSimulation <: Exception
    status::Union{Nothing, Bool}
end

"""Stop execution of the current simulation with an optional return status. The
status defaults to nothing."""
stop_simulation(status::Union{Nothing, Bool}=nothing) = throw(StopSimulation(status))

"""Stop execution of the current simulation and set the return status to true
to indicate success."""
succeed() = throw(StopSimulation(true))

"""Stop execution of the current simulation and set the return status to false
to indicate failure."""
fail() = throw(StopSimulation(false))

end # module RuleEngine
