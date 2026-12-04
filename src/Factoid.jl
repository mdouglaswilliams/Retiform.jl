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
    Factoid

Abstract supertype of fact-like objects: [`Fact`](@ref), [`Pattern`](@ref), and
[`Pragma`](@ref). Each has a `predicate` symbol and a tuple of `arguments`.
"""
abstract type Factoid end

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

# Compare facts by value, otherwise === is used. Sets and dictionaries use isequal, which
# must agree with hash; it differs from == for NaN and signed zeros.
Base.:(==)(x::Fact, y::Fact) = x.predicate == y.predicate && x.arguments == y.arguments
Base.isequal(x::Fact, y::Fact) = x.predicate == y.predicate &&
                                 isequal(x.arguments, y.arguments)
Base.hash(x::Fact, h::UInt) = hash(x.arguments, hash(x.predicate, hash(Fact, h)))

function Base.show(io::IO, fact::Fact)
    print(io, "$(fact.predicate)($(join(fact.arguments, ", ")))")
end

"""
    isfact(x)

Return `true` if `x` is a well-formed [`Fact`](@ref): its predicate is not a wildcard or
variable, and every argument is a number, a string, or a symbol that is not a wildcard or
variable.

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

# Required to test patterns for equality, otherwise === is used.
function Base.:(==)(x::Pattern, y::Pattern)
    x.predicate == y.predicate || return false
    length(x.arguments) == length(y.arguments) || return false
    for (x_i, y_i) in zip(x.arguments, y.arguments)
        x_i == y_i || return false
    end
    return true
end

# As for facts, isequal must agree with hash.
Base.isequal(x::Pattern, y::Pattern) = x.predicate == y.predicate &&
                                       isequal(x.arguments, y.arguments)
Base.hash(x::Pattern, h::UInt) = hash(x.arguments, hash(x.predicate, hash(Pattern, h)))
                    
function Base.show(io::IO, pattern::Pattern)
    print(io, "$(pattern.predicate)($(join(pattern.arguments, ", ")))")
end

"""
    ispattern(x)

Return `true` if `x` is a well-formed [`Pattern`](@ref): its predicate is not a wildcard or
variable, and every argument is a number, a string, or a symbol. Unlike in a fact, symbol
arguments may be wildcards or variables.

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
                                   isa(item, Symbol)),
                            x.arguments)

# Pragmas (TBD)

"""
    Pragma(predicate::Symbol, arguments::Tuple)

Placeholder for pragmas, whose meaning is not yet defined.
"""
struct Pragma <: Factoid
    predicate::Symbol
    arguments::Tuple
end
                    
function Base.show(io::IO, pragma::Pragma)
    print(io, "$(pragma.predicate)($(join(pragma.arguments, ", ")))")
end

"""
    ispragma(x)

Placeholder that always returns `false`, even for a [`Pragma`](@ref).
"""
ispragma(::Any) = false
