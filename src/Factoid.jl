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

"""
    Factoid

Abstract supertype of fact-like objects: [`Fact`](@ref), [`Pattern`](@ref), and
[`Pragma`](@ref). Each has a `predicate` symbol and its `arguments`: a tuple of positional
arguments, or for a fact or pattern, a named tuple of fields.
"""
abstract type Factoid end

"""
    Arguments

The type of the arguments of a [`Fact`](@ref) or [`Pattern`](@ref): a `Tuple` of positional
arguments, or a `NamedTuple` of fields.
"""
const Arguments = Union{Tuple, NamedTuple}

"""
    sort_fields(arguments)

Return `arguments` with any fields sorted by name, so that the order in which fields are
written does not matter. A named tuple with no fields becomes the empty tuple, as a fact
with no arguments is the same whether written `p()` or `p(;)`.
"""
sort_fields(arguments::Tuple) = arguments
sort_fields(::NamedTuple{()}) = ()
function sort_fields(arguments::NamedTuple{names}) where {names}
    issorted(names) && return arguments
    return NamedTuple{Tuple(sort!(collect(names)))}(arguments)
end

# Strings are quoted to distinguish them from symbols. Fields are shown as name=value.
show_argument(io::IO, arg) = arg isa AbstractString ? show(io, arg) : print(io, arg)

function Base.show(io::IO, x::Factoid)
    print(io, x.predicate, '(')
    if x.arguments isa NamedTuple
        for (i, (name, arg)) in enumerate(pairs(x.arguments))
            i > 1 && print(io, ", ")
            print(io, name, '=')
            show_argument(io, arg)
        end
    else
        for (i, arg) in enumerate(x.arguments)
            i > 1 && print(io, ", ")
            show_argument(io, arg)
        end
    end
    print(io, ')')
end

"""
    isfieldname(name::Symbol)

Return `true` if `name` can name a predicate or a field: it is not a wildcard or variable.
"""
isfieldname(name::Symbol) = !iswildcard(name) && !isdunderwildcard(name) && !isvariable(name)

"""
    field_names(arguments)

Return the field names of `arguments`, which are none for positional arguments.
"""
field_names(::Tuple) = ()
field_names(::NamedTuple{names}) where {names} = names

# Facts

"""
    Fact(predicate::Symbol, arguments::Tuple)
    Fact(predicate::Symbol, fields::NamedTuple)

A statement about constant values, either with positional arguments, such as
`parent(bob, al)`, or with named fields, such as `person(age=42, name=bob)`.

Fields are sorted by name, so the order in which they are given does not matter. A fact
with fields is never equal to one with positional arguments.

The constructor does not check its arguments; use [`isfact`](@ref) to test whether a fact
is well formed. Facts are compared and hashed by value.

# Examples
```jldoctest
julia> Fact(:parent, (:bob, :al))
parent(bob, al)

julia> Fact(:person, (name=:bob, age=42))
person(age=42, name=bob)
```
"""
struct Fact <: Factoid
    predicate::Symbol
    arguments::Arguments

    Fact(predicate::Symbol, arguments::Arguments) = new(predicate, sort_fields(arguments))
end

"""
    samearguments(op, x, y)

Return `true` if the arguments `x` and `y` have the same length, and the same field names
if they are named tuples, and each pair of arguments is equal by `op`, `==` or `isequal`.
Unlike in Julia, `true` and `false` are not equal to `1` and `0`. Positional arguments are
never the same as fields.
"""
samearguments(_, ::Arguments, ::Arguments) = false
samearguments(op, x::NamedTuple, y::NamedTuple) =
    keys(x) === keys(y) && samearguments(op, values(x), values(y))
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

Return `true` if `x` is a well-formed [`Fact`](@ref): its predicate and any field names are
not wildcards or variables, and every argument is a number, a Bool, a string, a symbol
that is not a wildcard or variable, or `nothing`, which signifies that the argument has no
value.

# Examples
```jldoctest
julia> isfact(Fact(:parent, (:bob, :al)))
true

julia> isfact(Fact(:parent, (:_x, :al)))
false

julia> isfact(Fact(:person, (name=:bob, age=42)))
true
```
"""
isfact(::Any) = false
isfact(x::Fact) = isfieldname(x.predicate) && isfact_arguments(x.arguments)

# A function barrier: the arguments' type is abstract in a fact, so it is dispatched on once,
# and they are then checked with their type known
isfact_arguments(arguments::Arguments) =
    all(isfieldname, field_names(arguments)) &&
    all(item->(isa(item, Bool) ||
               isa(item, Number) ||
               isa(item, String) ||
               isnothing(item) ||
               (isa(item, Symbol) &&
                !iswildcard(item) &&
                !isdunderwildcard(item) &&
                !isvariable(item))),
        arguments)

# Accessors

"""
    getindex(fact::Fact, name::Symbol)
    getindex(fact::Fact, i::Integer)

Return the value of the field `name` of a fact with fields, or the `i`th argument of a fact
with positional arguments, as in `fact[:age]` or `fact[1]`. The same works for an
[`Assertion`](@ref), so a rule's action can read `_p[:age]` from a fact bound to `_p`.

Throws a `KeyError` if the fact has no such field, a `BoundsError` if it has no such
argument, and an `ArgumentError` for a position in a fact with fields, whose fields are
found by name. See also [`haskey`](@ref Base.haskey(::Fact, ::Symbol)) and
[`get`](@ref Base.get(::Fact, ::Symbol, ::Any)).

# Examples
```jldoctest
julia> Fact(:person, (name=:bob, age=42))[:age]
42

julia> Fact(:parent, (:bob, :al))[2]
:al
```
"""
function Base.getindex(fact::Fact, name::Symbol)
    haskey(fact, name) || throw(KeyError(name))
    return getfield(fact.arguments, name)
end

function Base.getindex(fact::Fact, i::Integer)
    fact.arguments isa Tuple ||
        throw(ArgumentError("The fields of $fact are found by name, not position"))
    return fact.arguments[i]
end

"""
    haskey(fact::Fact, name::Symbol)

Return `true` if `fact` has the field `name`, even if its value is `nothing`. A fact with
positional arguments has no fields. The same works for an [`Assertion`](@ref).

# Examples
```jldoctest
julia> haskey(Fact(:person, (name=:bob, spouse=nothing)), :spouse)
true

julia> haskey(Fact(:person, (name=:bob,)), :spouse)
false
```
"""
Base.haskey(fact::Fact, name::Symbol) =
    fact.arguments isa NamedTuple && haskey(fact.arguments, name)

"""
    get(fact::Fact, name::Symbol, default)

Return the value of the field `name` of `fact`, or `default` if it has no such field. The
same works for an [`Assertion`](@ref).

# Examples
```jldoctest
julia> get(Fact(:person, (name=:bob,)), :city, "unknown")
"unknown"
```
"""
Base.get(fact::Fact, name::Symbol, default) = haskey(fact, name) ? fact[name] : default

# Patterns

"""
    Pattern(predicate::Symbol, arguments::Tuple)
    Pattern(predicate::Symbol, fields::NamedTuple)

A fact-like template whose arguments may include wildcards and variables, either positional,
such as `parent(_x, al)`, or named, such as `person(name=_n, age=_a)`.

Fields are sorted by name, as for a [`Fact`](@ref). A pattern with fields will match a fact
that has at least those fields; one with positional arguments will match a fact with
positional arguments.

The constructor does not check its arguments; use [`ispattern`](@ref) to test whether a
pattern is well formed. Patterns are compared and hashed by value.

# Examples
```jldoctest
julia> Pattern(:parent, (:_x, :al))
parent(_x, al)

julia> Pattern(:person, (name=:_n, age=:_a))
person(age=_a, name=_n)
```
"""
struct Pattern <: Factoid
    predicate::Symbol
    arguments::Arguments

    Pattern(predicate::Symbol, arguments::Arguments) =
        new(predicate, sort_fields(arguments))
end

# Compare patterns by value, as for facts, otherwise === is used.
Base.:(==)(x::Pattern, y::Pattern) = x.predicate == y.predicate &&
                                     samearguments(==, x.arguments, y.arguments)
Base.isequal(x::Pattern, y::Pattern) = x.predicate == y.predicate &&
                                       samearguments(isequal, x.arguments, y.arguments)
Base.hash(x::Pattern, h::UInt) = hash(x.arguments, hash(x.predicate, hash(Pattern, h)))

"""
    ispattern(x)

Return `true` if `x` is a well-formed [`Pattern`](@ref): its predicate and any field names
are not wildcards or variables, and every argument is a number, a string, a symbol, or
`nothing`. Unlike in a fact, symbol arguments may be wildcards or variables, but `__` may
only be the last positional argument. It may not be a field, as a pattern with fields
already matches facts with more fields.

# Examples
```jldoctest
julia> ispattern(Pattern(:parent, (:_x, :al)))
true

julia> ispattern(Pattern(:_x, (:bob, :al)))
false

julia> ispattern(Pattern(:person, (name=:_n,)))
true
```
"""
ispattern(::Any) = false
ispattern(x::Pattern) = isfieldname(x.predicate) &&
                        all(isfieldname, field_names(x.arguments)) &&
                        all(item->(isa(item, Bool) ||
                                   isa(item, Number) ||
                                   isa(item, String) ||
                                   isnothing(item) ||
                                   isa(item, Symbol)),
                            x.arguments) &&
                        !any(isdunderwildcard, x.arguments isa NamedTuple ?
                                               x.arguments : x.arguments[1:end-1])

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
