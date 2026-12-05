#   _______________       ____        _              _ _   |  Julia Rules Engine
#  /\              \     |  _ \ _   _| | ___  ___   (_) |  |
#  \_|  Rules.jl   |     | |_) | | | | |/ _ \/ __|  | | |  |
#    |             |     |  _ <| |_| | |  __/\__ \_ | | |  |  M. Douglas Williams
#    | 1. ________ |     |_| \_\\__,_|_|\___||___(_)/ |_|  |  and other contributors
#    | 2. ________ |                              |__/     |
#    | 3. ________ |                                       |
#    |   __________|_                                      |
#     \_/____________/                                     |
#
# A Hybrid Forward and Backward Chaining Rule-Based Inference Engine and Language in Julia
#
# Licensed under the MIT License. See LICENSE.md file in the project root for full license
# information.

"""
    Rules

A hybrid forward and backward chaining rule-based inference engine and language in Julia.
"""
module Rules

using DataStructures: SortedDict
using OrderedCollections: OrderedDict, OrderedSet

export iswildcard, isdunderwildcard, isvariable
export Factoid, Fact, Pattern, isfact, ispattern
export Assertion
export Ruleset, @rule, @facts
export Inference, @inference, current_inference, active_inference
export set_inference_strategy!, wm
export @posit, @replace, retract, activate, start_inference, graph_network
export greet, stop_simulation, succeed, fail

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

"Print the Rules.jl greeting."
function greet()
    printstyled(raw"""
                 _______________       ____        _              _ _ 
                /\              \     |  _ \ _   _| | ___  ___   (_) |
                \_|  Rules.jl   |     | |_) | | | | |/ _ \/ __|  | | |
                  |             |     |  _ <| |_| | |  __/\__ \_ | | |
                  | 1. ________ |     |_| \_\\__,_|_|\___||___(_)/ |_|
                  | 2. ________ |                              |__/   
                  | 3. ________ |                                     
                  |   __________|_                                    
                  \_/____________/                                   

        A Hybrid Rule-Based Inference Engine and Language in Julia
        Rules.jl Version 0.1.0 2026-12-05
        
        Dr. Doug Williams, Adam Durkes, Joe Heikoff, Rahaf Alghamdi
        Rob Jack, Jasmeen Kaur, Thomas Odem, Emma Weffald
        """, color=:yellow)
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

end # module Rules
