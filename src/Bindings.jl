#   _______________       ____        _              _ _   |  Julia Rules Engine
#  /\              \     |  _ \ _   _| | ___  ___   (_) |  |  
#  \_| RuleEngine  |     | |_) | | | | |/ _ \/ __|  | | |  |  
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
    return extend_unchecked(bindings, variable, value)
end

"""
    extend_unchecked(bindings::Bindings, variable::Symbol, value)

Return new bindings that add `variable => value` to `bindings`, as [`extend`](@ref) does,
but without checking that `variable` is a variable that is not yet bound. The engine uses
it where it already knows, as checking makes a string from the symbol each time.
"""
extend_unchecked(bindings::Bindings, variable::Symbol, value) =
    # This constructor is not documented by Base, so it is only used here.
    Base.ImmutableDict(bindings, variable => value)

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

# As for facts, isequal must agree with hash. Equal matches have equal assertions, so a
# match is hashed by its assertions alone, which is much cheaper than hashing its bindings.
# The bindings of a match follow from its assertions, so matches that differ in them alone
# are rare, and are still told apart by isequal.
Base.:(==)(x::Match, y::Match) = x.assertions == y.assertions && x.bindings == y.bindings
Base.isequal(x::Match, y::Match) = isequal(x.assertions, y.assertions) &&
                                   isequal(x.bindings, y.bindings)
function Base.hash(x::Match, h::UInt)
    h = hash(Match, h)
    # A loop, as the tuple's length isn't known, which makes hashing it as a whole slow
    for i in eachindex(x.assertions)
        h = hash(x.assertions[i], h)
    end
    return h
end

function Base.show(io::IO, match::Match)
    pairs = ["$variable=>$value($(typeof(value)))" for (variable, value) in match.bindings]
    print(io, "([$(join(match.assertions, ", "))], {$(join(pairs, ", "))})")
end

"The match with no assertions and no bindings."
const null_match = Match((), null_bindings)
