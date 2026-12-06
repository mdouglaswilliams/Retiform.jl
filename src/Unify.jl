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

"""
    unify(pattern::Pattern, fact::Fact, bindings::Bindings=null_bindings)

Match `pattern` against `fact` under `bindings`. Return the bindings extended with any newly
bound variables, or `nothing` if there is no match.

The wildcard `:_` matches any one argument. The wildcard `:__` matches one or more remaining
arguments, and must come last.
"""
function unify(pattern::Pattern, fact::Fact, bindings::Bindings=null_bindings)
    pattern.predicate === fact.predicate || return nothing
    n_pattern, n_fact = length(pattern.arguments), length(fact.arguments)
    for (i, item) in enumerate(pattern.arguments)
        i <= n_fact || return nothing
        value = fact.arguments[i]
        if isdunderwildcard(item)
            i == n_pattern || throw(ArgumentError("__ must come last in $pattern"))
            return bindings
        elseif iswildcard(item)
            continue
        elseif isvariable(item) && !haskey(bindings, item)
            bindings = extend(bindings, item, value)
        else
            expected = isvariable(item) ? bindings[item] : item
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
