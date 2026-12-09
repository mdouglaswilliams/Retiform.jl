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

# The kinds of pattern argument
const CONSTANT_ARGUMENT = 0x00
const WILDCARD_ARGUMENT = 0x01
const DUNDER_ARGUMENT = 0x02
const VARIABLE_ARGUMENT = 0x03

"""
    argument_kinds(pattern::Pattern)::Vector{UInt8}

Return the kind of each argument of `pattern`: a constant, the wildcard `_`, the wildcard
`__`, or a variable. Working them out once for a pattern saves [`unify`](@ref) from doing so
for every fact, as `isvariable` makes a string from its symbol.
"""
argument_kinds(pattern::Pattern) = UInt8[isdunderwildcard(item) ? DUNDER_ARGUMENT :
                                         iswildcard(item) ? WILDCARD_ARGUMENT :
                                         isvariable(item) ? VARIABLE_ARGUMENT :
                                         CONSTANT_ARGUMENT
                                         for item in pattern.arguments]

"""
    unify(pattern::Pattern, fact::Fact, bindings::Bindings=null_bindings,
          kinds=argument_kinds(pattern))

Match `pattern` against `fact` under `bindings`. Return the bindings extended with any newly
bound variables, or `nothing` if there is no match. `kinds` are the pattern's
[`argument_kinds`](@ref RuleEngine.argument_kinds), which a caller can work out once.

The wildcard `:_` matches any one argument. The wildcard `:__` matches one or more remaining
arguments, and must come last.

A pattern with fields matches a fact with fields that has every field the pattern names,
whatever other fields the fact has, by matching the values of those fields. A pattern with
positional arguments matches only a fact with positional arguments, and the reverse.
"""
function unify(pattern::Pattern, fact::Fact, bindings::Bindings=null_bindings,
               kinds::Vector{UInt8}=argument_kinds(pattern))
    pattern.predicate === fact.predicate || return nothing
    pattern.arguments isa NamedTuple && return unify_fields(pattern, fact, bindings, kinds)
    # A positional pattern does not match a fact with fields
    fact.arguments isa Tuple || return nothing
    n_pattern, n_fact = length(pattern.arguments), length(fact.arguments)
    for i in 1:n_pattern
        i <= n_fact || return nothing
        kind = kinds[i]
        if kind === DUNDER_ARGUMENT
            i == n_pattern || throw(ArgumentError("__ must come last in $pattern"))
            return bindings
        end
        bindings = unify_argument(pattern.arguments[i], kind, fact.arguments[i], bindings)
        isnothing(bindings) && return nothing
    end
    return n_pattern == n_fact ? bindings : nothing
end

"""
    unify_fields(pattern::Pattern, fact::Fact, bindings::Bindings, kinds::Vector{UInt8})

Match the fields of `pattern` against those of `fact`, as [`unify`](@ref) does for a
pattern with fields. The fields of both are sorted by name, and `kinds` are in the same
order as the pattern's fields.
"""
function unify_fields(pattern::Pattern, fact::Fact, bindings::Bindings,
                      kinds::Vector{UInt8})
    # A pattern with fields does not match a fact with positional arguments
    fields = fact.arguments
    fields isa NamedTuple || return nothing
    for (i, (name, item)) in enumerate(pairs(pattern.arguments))
        haskey(fields, name) || return nothing
        kind = kinds[i]
        kind === DUNDER_ARGUMENT &&
            throw(ArgumentError("__ cannot be the value of a field, given $pattern"))
        bindings = unify_argument(item, kind, getfield(fields, name), bindings)
        isnothing(bindings) && return nothing
    end
    return bindings
end

"""
    unify_argument(item, kind::UInt8, value, bindings::Bindings)

Match one pattern argument or field `item`, of the given kind, against `value`. Return the
bindings, extended if `item` is a variable bound for the first time, or `nothing` if there
is no match. The wildcard `:__` is handled by the caller.
"""
@inline function unify_argument(item, kind::UInt8, value, bindings::Bindings)
    kind === WILDCARD_ARGUMENT && return bindings
    if kind === VARIABLE_ARGUMENT && !haskey(bindings, item)
        return extend_unchecked(bindings, item, value)
    end
    expected = kind === VARIABLE_ARGUMENT ? bindings[item] : item
    return samevalue(expected, value) ? bindings : nothing
end

"""
    samevalue(x, y)

Return `true` if `x` and `y` are the same value for matching. Values are compared with
`isequal`, as sets and dictionaries do, except that `true` and `false` are not the same as
`1` and `0`.
"""
samevalue(x, y) = isequal(x, y) && isa(x, Bool) == isa(y, Bool)
