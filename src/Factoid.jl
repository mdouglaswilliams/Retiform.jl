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

"A Factoid is a abstract type representing a fact-like object."
abstract type Factoid end

# Facts

struct Fact <: Factoid
    predicate::Symbol
    arguments::Tuple
end

# Compare facts by value, otherwise === is used. Equal facts must also hash equally.
Base.:(==)(x::Fact, y::Fact) = x.predicate == y.predicate && x.arguments == y.arguments
Base.hash(x::Fact, h::UInt) = hash(x.arguments, hash(x.predicate, hash(Fact, h)))

function Base.show(io::IO, fact::Fact)
    print(io, "$(fact.predicate)($(join(fact.arguments, ", ")))")
end

"Returns true when its argument is a fact."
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

# Equal patterns must also hash equally.
Base.hash(x::Pattern, h::UInt) = hash(x.arguments, hash(x.predicate, hash(Pattern, h)))
                    
function Base.show(io::IO, pattern::Pattern)
    print(io, "$(pattern.predicate)($(join(pattern.arguments, ", ")))")
end

"Returns true when its argument is a pattern."
ispattern(::Any) = false
ispattern(x::Pattern) = !iswildcard(x.predicate) && !isdunderwildcard(x.predicate) &&
                        !isvariable(x.predicate) &&
                        all(item->(isa(item, Bool) ||
                                   isa(item, Number) ||
                                   isa(item, String) ||
                                   isa(item, Symbol)),
                            x.arguments)

# Pragmas (TBD)

struct Pragma <: Factoid
    predicate::Symbol
    arguments::Tuple
end
                    
function Base.show(io::IO, pragma::Pragma)
    print(io, "$(pragma.predicate)($(join(pragma.arguments, ", ")))")
end

ispragma(::Any) = false
