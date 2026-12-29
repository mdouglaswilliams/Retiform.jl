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

Match `pattern` against `fact` under `bindings`. The fact's predicate must be the pattern's
or one of its subclasses; see [`@class`](@ref). Return the bindings extended with any newly
bound variables, or `nothing` if there is no match. `kinds` are the pattern's
[`argument_kinds`](@ref Retiform.argument_kinds), which a caller can work out once.

The wildcard `:_` matches any one argument. The wildcard `:__` matches one or more remaining
arguments, and must come last.

A pattern with fields matches a fact with fields that has every field the pattern names,
whatever other fields the fact has, by matching the values of those fields. A pattern with
positional arguments matches only a fact with positional arguments, and the reverse.
"""
function unify(pattern::Pattern, fact::Fact, bindings::Bindings=null_bindings,
               kinds::Vector{UInt8}=argument_kinds(pattern))
    # A fact also matches the patterns of its predicate's superclasses
    pattern.predicate === fact.predicate || is_subclass(fact.predicate, pattern.predicate) ||
        return nothing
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

# ------------------------------------------------------------------------------
# Goals
# ------------------------------------------------------------------------------

"""
    unify_goal(head::Pattern, goal::Pattern)::Union{Bindings, Nothing}

Return the bindings of the variables of a backward rule's goal, `head`, that make it agree
with a posted `goal`, or `nothing` if they cannot agree. The head's predicate must be the
goal's or one of its subclasses. A constant of `head` must be the
same as a constant of `goal`, and a variable of `head` is bound to a constant of `goal`,
consistently if it is repeated. A variable or wildcard of `goal` agrees with anything and
binds nothing. Fields are compared by name, and a field that only one of them has is no
constraint. The wildcard `__` ends the comparison of positional arguments.
"""
function unify_goal(head::Pattern, goal::Pattern)::Union{Bindings, Nothing}
    # A goal is also proved by the backward rules of its predicate's subclasses
    head.predicate === goal.predicate || is_subclass(head.predicate, goal.predicate) ||
        return nothing
    head_arguments, goal_arguments = head.arguments, goal.arguments
    (head_arguments isa NamedTuple) == (goal_arguments isa NamedTuple) || return nothing
    bindings = null_bindings
    if head_arguments isa NamedTuple
        for (name, item) in pairs(head_arguments)
            haskey(goal_arguments, name) || continue
            bindings = unify_goal_argument(item, getfield(goal_arguments, name), bindings)
            isnothing(bindings) && return nothing
        end
        return bindings
    end
    n_head, n_goal = length(head_arguments), length(goal_arguments)
    for i in 1:max(n_head, n_goal)
        if (i <= n_head && isdunderwildcard(head_arguments[i])) ||
           (i <= n_goal && isdunderwildcard(goal_arguments[i]))
            return bindings
        end
        i <= n_head && i <= n_goal || return nothing
        bindings = unify_goal_argument(head_arguments[i], goal_arguments[i], bindings)
        isnothing(bindings) && return nothing
    end
    return bindings
end

"Match one argument of a rule's goal against one of a posted goal, for `unify_goal`."
function unify_goal_argument(item, value, bindings::Bindings)
    (isvariable(value) || iswildcard(value) || iswildcard(item)) && return bindings
    if isvariable(item)
        haskey(bindings, item) || return extend_unchecked(bindings, item, value)
        return samevalue(bindings[item], value) ? bindings : nothing
    end
    return samevalue(item, value) ? bindings : nothing
end

"Return `pattern` with its arguments, or the values of its fields, mapped by `f`."
map_arguments(f, pattern::Pattern) =
    Pattern(pattern.predicate,
            pattern.arguments isa NamedTuple ?
                NamedTuple{keys(pattern.arguments)}(map(f, values(pattern.arguments))) :
                map(f, pattern.arguments))

"""
    substitute(pattern::Pattern, bindings::Bindings)::Pattern

Return `pattern` with each variable that `bindings` binds replaced by its value. Other
variables and wildcards are kept.
"""
substitute(pattern::Pattern, bindings::Bindings)::Pattern =
    map_arguments(item -> isvariable(item) && haskey(bindings, item) ? bindings[item] : item,
                  pattern)

"""
    canonical_goal(pattern::Pattern)::Pattern

Return `pattern` with its variables renamed, in the order they first appear, to `_g1`,
`_g2`, and so on, so that goals that are the same up to the names of their variables are
equal.
"""
function canonical_goal(pattern::Pattern)::Pattern
    names = Dict{Symbol, Symbol}()
    return map_arguments(pattern) do item
        isvariable(item) || return item
        get!(() -> Symbol("_g", length(names) + 1), names, item)
    end
end

"""
    isground(pattern::Pattern)::Bool

Return `true` if `pattern` has no variables or wildcards, so it can be asserted as a fact.
"""
isground(pattern::Pattern)::Bool =
    !any(item -> isvariable(item) || iswildcard(item) || isdunderwildcard(item),
         values(pattern.arguments))
