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

include("Variable.jl")
include("Factoid.jl")
include("Assertion.jl")
include("Bindings.jl")
include("Counts.jl")
include("Unify.jl")
include("Rule_DSL.jl")
include("Network.jl")
include("Inference.jl")

end # module Rules
