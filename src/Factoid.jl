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
    Factoid

Abstract supertype of fact-like objects: [`Fact`](@ref), [`Pattern`](@ref), and
[`Pragma`](@ref). Each has a `predicate` symbol and a tuple of `arguments`.
"""
abstract type Factoid end

# Strings are quoted to distinguish them from symbols.
function Base.show(io::IO, x::Factoid)
    print(io, x.predicate, '(')
    join(io, (arg isa AbstractString ? repr(arg) : arg for arg in x.arguments), ", ")
    print(io, ')')
end

# Facts

"""
    Fact(predicate::Symbol, arguments::Tuple)

A statement about constant values, such as `parent(bob, al)`.

The constructor does not check its arguments; use [`isfact`](@ref) to test whether a fact
is well formed. Facts are compared and hashed by value.

# Examples
```jldoctest
julia> Fact(:parent, (:bob, :al))
parent(bob, al)
```
"""
struct Fact <: Factoid
    predicate::Symbol
    arguments::Tuple
end

"""
    samearguments(op, x::Tuple, y::Tuple)

Return `true` if `x` and `y` have the same length and each pair of arguments is equal by
`op`, `==` or `isequal`. Unlike in Julia, `true` and `false` are not equal to `1` and `0`.
"""
function samearguments(op, x::Tuple, y::Tuple)
    length(x) == length(y) || return false
    for (x_i, y_i) in zip(x, y)
        op(x_i, y_i) && isa(x_i, Bool) == isa(y_i, Bool) || return false
    end
    return true
end

# Compare facts by value, otherwise === is used. Sets and dictionaries use isequal, which
# must agree with hash; it differs from == for NaN and signed zeros. Hashes may still
# collide for true and 1, which is allowed.
Base.:(==)(x::Fact, y::Fact) = x.predicate == y.predicate &&
                               samearguments(==, x.arguments, y.arguments)
Base.isequal(x::Fact, y::Fact) = x.predicate == y.predicate &&
                                 samearguments(isequal, x.arguments, y.arguments)
Base.hash(x::Fact, h::UInt) = hash(x.arguments, hash(x.predicate, hash(Fact, h)))

"""
    isfact(x)

Return `true` if `x` is a well-formed [`Fact`](@ref): its predicate is not a wildcard or
variable, and every argument is a number, a string, a symbol that is not a wildcard or
variable, or `nothing` for a field that has no value.

# Examples
```jldoctest
julia> isfact(Fact(:parent, (:bob, :al)))
true

julia> isfact(Fact(:parent, (:_x, :al)))
false
```
"""
isfact(::Any) = false
isfact(x::Fact) = !iswildcard(x.predicate) && !isdunderwildcard(x.predicate) &&
                  !isvariable(x.predicate) &&
                  all(item->(isa(item, Bool) ||
                             isa(item, Number) ||
                             isa(item, String) ||
                             isnothing(item) ||
                             (isa(item, Symbol) &&
                              !iswildcard(item) &&
                              !isdunderwildcard(item) &&
                              !isvariable(item))),
                      x.arguments)

# Patterns

"""
    Pattern(predicate::Symbol, arguments::Tuple)

A fact-like template whose arguments may include wildcards and variables, such as
`parent(_x, al)`.

The constructor does not check its arguments; use [`ispattern`](@ref) to test whether a
pattern is well formed. Patterns are compared and hashed by value.

# Examples
```jldoctest
julia> Pattern(:parent, (:_x, :al))
parent(_x, al)
```
"""
struct Pattern <: Factoid
    predicate::Symbol
    arguments::Tuple
end

# Compare patterns by value, as for facts, otherwise === is used.
Base.:(==)(x::Pattern, y::Pattern) = x.predicate == y.predicate &&
                                     samearguments(==, x.arguments, y.arguments)
Base.isequal(x::Pattern, y::Pattern) = x.predicate == y.predicate &&
                                       samearguments(isequal, x.arguments, y.arguments)
Base.hash(x::Pattern, h::UInt) = hash(x.arguments, hash(x.predicate, hash(Pattern, h)))

"""
    ispattern(x)

Return `true` if `x` is a well-formed [`Pattern`](@ref): its predicate is not a wildcard or
variable, and every argument is a number, a string, a symbol, or `nothing`. Unlike in a
fact, symbol arguments may be wildcards or variables, but `__` may only be the last argument.

# Examples
```jldoctest
julia> ispattern(Pattern(:parent, (:_x, :al)))
true

julia> ispattern(Pattern(:_x, (:bob, :al)))
false
```
"""
ispattern(::Any) = false
ispattern(x::Pattern) = !iswildcard(x.predicate) && !isdunderwildcard(x.predicate) &&
                        !isvariable(x.predicate) &&
                        all(item->(isa(item, Bool) ||
                                   isa(item, Number) ||
                                   isa(item, String) ||
                                   isnothing(item) ||
                                   isa(item, Symbol)),
                            x.arguments) &&
                        !any(isdunderwildcard, x.arguments[1:end-1])

# Pragmas (TBD)

"""
    Pragma(predicate::Symbol, arguments::Tuple)

Placeholder for pragmas, whose meaning is not yet defined.
"""
struct Pragma <: Factoid
    predicate::Symbol
    arguments::Tuple
end

"""
    ispragma(x)

Placeholder that always returns `false`, even for a [`Pragma`](@ref).
"""
ispragma(::Any) = false
