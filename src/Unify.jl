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
"""
function unify(pattern::Pattern, fact::Fact, bindings::Bindings=null_bindings,
               kinds::Vector{UInt8}=argument_kinds(pattern))
    pattern.predicate === fact.predicate || return nothing
    n_pattern, n_fact = length(pattern.arguments), length(fact.arguments)
    for i in 1:n_pattern
        i <= n_fact || return nothing
        item, kind, value = pattern.arguments[i], kinds[i], fact.arguments[i]
        if kind === DUNDER_ARGUMENT
            i == n_pattern || throw(ArgumentError("__ must come last in $pattern"))
            return bindings
        elseif kind === WILDCARD_ARGUMENT
            continue
        elseif kind === VARIABLE_ARGUMENT && !haskey(bindings, item)
            bindings = extend_unchecked(bindings, item, value)
        else
            expected = kind === VARIABLE_ARGUMENT ? bindings[item] : item
            samevalue(expected, value) || return nothing
        end
    end
    return n_pattern == n_fact ? bindings : nothing
end

"""
    samevalue(x, y)

Return `true` if `x` and `y` are the same value for matching. Values are compared with
`isequal`, as sets and dictionaries do, except that `true` and `false` are not the same as
`1` and `0`.
"""
samevalue(x, y) = isequal(x, y) && isa(x, Bool) == isa(y, Bool)
