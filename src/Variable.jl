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
#
# Variable.jl
#
# Wildcards and Variable Symbols
#
# The wildcard symbol is :_ and the double underscore wildcard symbol is :__. Variable
# symbols are symbols that begin with a single underscore followed by an identifier that
# does not itself begin with an underscore, for example: :_x and :_parent. Symbols such
# as :___, :__x, and :_1 are neither wildcards nor variables.

"""
    iswildcard(x)

Return `true` if `x` is the wildcard symbol `:_`.
"""
iswildcard(::Any) = false
iswildcard(x::Symbol) = x === :_

"""
    isdunderwildcard(x)

Return `true` if `x` is the double underscore wildcard symbol `:__`.
"""
isdunderwildcard(::Any) = false
isdunderwildcard(x::Symbol) = x === :__

"""
    isvariable(x)

Return `true` if `x` is a variable symbol: a single underscore followed by an identifier
that does not begin with an underscore, such as `:_x` or `:_parent`.
"""
isvariable(::Any) = false
function isvariable(x::Symbol)
    str = String(x)
    startswith(str, '_') || return false
    rest = SubString(str, 2)
    isempty(rest) && return false
    first(rest) != '_' && Base.is_id_start_char(first(rest)) || return false
    all(Base.is_id_char, rest)
end
