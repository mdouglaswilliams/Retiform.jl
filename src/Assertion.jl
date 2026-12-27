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

# The verb for making an assertion is @posit, since @assert is already taken by Base.

"""
    Assertion(seq::Integer, fact::Fact)

A fact asserted into working memory, identified by its sequence number `seq`.

Throws an `ArgumentError` if `fact` is not well formed; see [`isfact`](@ref).
"""
struct Assertion
    seq::Int64
    fact::Fact

    function Assertion(seq::Integer, fact::Fact)
        isfact(fact) || throw(ArgumentError("not a well-formed fact: $fact"))
        new(seq, fact)
    end
end

# Assertions are compared with ===, the default, so assertions are equal only if their
# sequence numbers are. Hashing the sequence number alone is therefore consistent, and
# saves hashing the fact, which the default hash would do.
Base.hash(x::Assertion, h::UInt) = hash(x.seq, hash(Assertion, h))

# The fields and arguments of an assertion are those of its fact.
Base.getindex(x::Assertion, key::Union{Symbol, Integer}) = x.fact[key]
Base.haskey(x::Assertion, name::Symbol) = haskey(x.fact, name)
Base.get(x::Assertion, name::Symbol, default) = get(x.fact, name, default)

# Show the short form within other output, and include the fact when shown on its own.
Base.show(io::IO, x::Assertion) = print(io, "f-", x.seq)
Base.show(io::IO, ::MIME"text/plain", x::Assertion) = print(io, x, ": ", x.fact)

"""
    Goal(seq::Integer, pattern::Pattern)

A goal posted for backward chaining: a pattern, which may have variables and wildcards,
that backward rules are wanted to prove. A goal flows through the rule network like an
[`Assertion`](@ref), as the first element of a match, but it is never in working memory, so
it can't be retracted or modified.

A goal's sequence number `seq` is negative, counting down from -1, so that it never equals
the sequence number of an assertion. Goal -1 is shown as `g-1`.

Throws an `ArgumentError` if `seq` is not negative.
"""
struct Goal
    seq::Int64
    pattern::Pattern

    function Goal(seq::Integer, pattern::Pattern)
        seq < 0 || throw(ArgumentError("a goal's sequence number must be negative: $seq"))
        new(seq, pattern)
    end
end

# Goals are compared with ===, as assertions are, and hashed by their sequence numbers.
Base.hash(x::Goal, h::UInt) = hash(x.seq, hash(Goal, h))

Base.show(io::IO, x::Goal) = print(io, "g-", -x.seq)
Base.show(io::IO, ::MIME"text/plain", x::Goal) = print(io, x, ": ", x.pattern)
