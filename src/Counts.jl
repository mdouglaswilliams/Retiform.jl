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
    Counts()

Match counts for existential patterns. A match that has not been counted has a count of 0.
"""
struct Counts
    table::Dict{Match, Int64}
    Counts() = new(Dict{Match, Int64}())
end

Base.getindex(counts::Counts, match::Match) = get(counts.table, match, 0)

function Base.delete!(counts::Counts, match::Match)
    delete!(counts.table, match)
    return counts
end

"Add one to the count for `match` and return the new count."
increment!(counts::Counts, match::Match) = counts.table[match] = counts[match] + 1

"Subtract one from the count for `match` and return the new count, which can't be negative."
function decrement!(counts::Counts, match::Match)
    count = counts[match] - 1
    count >= 0 || error("count decremented below zero for $match")
    # A missing match counts as 0, so there is no need to store one.
    count == 0 ? delete!(counts, match) : (counts.table[match] = count)
    return count
end
