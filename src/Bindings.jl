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

Throws an `ArgumentError` if `variable` is not a variable symbol or is already bound; see
[`isvariable`](@ref).
"""
function extend(bindings::Bindings, variable::Symbol, value)
    isvariable(variable) || throw(ArgumentError("$variable is not a variable"))
    haskey(bindings, variable) && throw(ArgumentError("$variable is already bound"))
    # This constructor is not documented by Base, so it is only used here.
    Base.ImmutableDict(bindings, variable => value)
end

"The empty bindings."
const null_bindings = Bindings()

# Matches

"""
    Match(assertions, bindings::Bindings)

A sequence of assertions and the bindings that unify them. The assertions are stored as a
tuple, so a match cannot be modified. Matches are compared and hashed by value.
"""
struct Match
    assertions::Tuple{Vararg{Assertion}}
    bindings::Bindings

    Match(assertions, bindings::Bindings) = new(Tuple(assertions), bindings)
end

# As for facts, isequal must agree with hash.
Base.:(==)(x::Match, y::Match) = x.assertions == y.assertions && x.bindings == y.bindings
Base.isequal(x::Match, y::Match) = isequal(x.assertions, y.assertions) &&
                                   isequal(x.bindings, y.bindings)
Base.hash(x::Match, h::UInt) = hash(x.bindings, hash(x.assertions, hash(Match, h)))

function Base.show(io::IO, match::Match)
    pairs = ["$variable=>$value($(typeof(value)))" for (variable, value) in match.bindings]
    print(io, "([$(join(match.assertions, ", "))], {$(join(pairs, ", "))})")
end

"The match with no assertions and no bindings."
const null_match = Match((), null_bindings)

"""
    issuffix(x::Match, y::Match)

Return `true` if the assertions of `y` end with the assertions of `x`.
"""
function issuffix(x::Match, y::Match)
    offset = length(y.assertions) - length(x.assertions)
    offset >= 0 || return false
    all(i -> x.assertions[i] === y.assertions[offset + i], eachindex(x.assertions))
end
