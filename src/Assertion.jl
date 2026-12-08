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

# Show the short form within other output, and include the fact when shown on its own.
Base.show(io::IO, x::Assertion) = print(io, "f-", x.seq)
Base.show(io::IO, ::MIME"text/plain", x::Assertion) = print(io, x, ": ", x.fact)
