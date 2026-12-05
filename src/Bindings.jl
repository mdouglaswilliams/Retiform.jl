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

# Bindings

"""
    Bindings()

An immutable association of variables to values. Use [`extend`](@ref) to add a binding.
"""
const Bindings = Base.ImmutableDict{Symbol, Any}

"""
    extend(bindings::Bindings, variable::Symbol, value)

Return new bindings that add `variable => value` to `bindings`, which is left unchanged.

Throws an `ArgumentError` if `variable` is already bound.
"""
function extend(bindings::Bindings, variable::Symbol, value)
    haskey(bindings, variable) && throw(ArgumentError("$variable is already bound"))
    # This constructor is not documented by Base, so it is only used here.
    Base.ImmutableDict(bindings, variable => value)
end

"The empty bindings."
const null_bindings = Bindings()

# Matches

"""
    Match(assertions::Vector{Assertion}, bindings::Bindings)

A list of assertions and the bindings that unify them.
"""
struct Match
    assertions::Vector{Assertion}
    bindings::Bindings
end

function Base.show(io::IO, match::Match)
    pairs = ["$variable=>$value($(typeof(value)))" for (variable, value) in match.bindings]
    print(io, "([$(join(match.assertions, ", "))], {$(join(pairs, ", "))})")
end

"The match with no assertions and no bindings."
const null_match = Match(Assertion[], null_bindings)

"""
    issuffix(x::Match, y::Match)

Return `true` if the assertions of `y` end with the assertions of `x`.
"""
function issuffix(x::Match, y::Match)
    offset = length(y.assertions) - length(x.assertions)
    offset >= 0 || return false
    all(i -> x.assertions[i] === y.assertions[offset + i], eachindex(x.assertions))
end
