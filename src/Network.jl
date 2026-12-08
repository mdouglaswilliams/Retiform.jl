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
    AbstractNode

Abstract supertype of the nodes in the matching network: [`MatchNode`](@ref),
[`JoinNode`](@ref), and [`RuleNode`](@ref).

Every node has an `id`, a vector of `successors` to which it passes matches, and an
`OrderedSet` of `matches`, which keeps them in the order they were added.
"""
abstract type AbstractNode end

"""
    print_node([io::IO,] node::AbstractNode; indent="")

Print the contents of `node` on `io`, which defaults to `stdout`, for debugging. Each line
starts with `indent`.
"""
print_node(node::AbstractNode; indent="") = print_node(stdout, node; indent)

"Print the matches of `node` on `io`, if there are any."
function print_matches(io::IO, node::AbstractNode, indent)
    isempty(node.matches) && return
    println(io, indent, "  Matches:")
    for (i, match) in enumerate(node.matches)
        println(io, indent, "    $i: $match")
    end
end

# MatchNode

"""
    struct MatchNode

A node that matches assertions against the pattern of one rule precondition.

# Fields
- `id::String`: the identifier of the node
- `successors::Vector{AbstractNode}`: the nodes to which matches are passed
- `matches::OrderedSet{Match}`: the current matches
- `precondition::Precondition`: the precondition whose pattern is matched
- `match_functions::Vector{Function}`: the constraint functions checked for each match
- `n::Base.RefValue{Int64}`: a mutable count, read and updated with `n[]`
- `by_assertion::Dict{Int64, Match}`: each match, by the sequence number of its one
  assertion, so that a retraction finds it without searching
"""
struct MatchNode <: AbstractNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    precondition::Precondition
    match_functions::Vector{Function}
    n::Base.RefValue{Int64}
    by_assertion::Dict{Int64, Match}

    function MatchNode(id, successors, matches, precondition, match_functions, n)
        by_assertion = Dict{Int64, Match}(only(m.assertions).seq => m for m in matches)
        new(id, successors, matches, precondition, match_functions, n, by_assertion)
    end
end

function print_node(io::IO, node::MatchNode; indent="")
    println(io, indent, "Match node: $(node.id)")
    println(io, indent, "  n = $(node.n[])")
    print_matches(io, node, indent)
end

# JoinNodes

"""
    JoinNode

Abstract supertype of nodes that join the matches from a preceding join node, on the
left, with those of a match node, on the right: [`BindingJoinNode`](@ref) and
[`ExistentialJoinNode`](@ref).
"""
abstract type JoinNode <: AbstractNode end

"""
    struct BindingJoinNode

A join node for a precondition that binds variables.

# Fields
- `id::String`: the identifier of the node
- `successors::Vector{AbstractNode}`: the nodes to which matches are passed
- `matches::OrderedSet{Match}`: the current matches
- `left::Union{JoinNode, Nothing}`: the preceding join node, or nothing
- `right::Union{MatchNode, Nothing}`: the match node, or nothing
- `join_functions::Vector{Function}`: the constraint functions checked for each join
- `edge_weights::Dict{AbstractNode, Int64}`: a weight for each edge to another node
- `by_right::Dict{Int64, OrderedSet{Match}}`: the matches joined from each right match, by
  the sequence number of its assertion, which is the first assertion of a joined match
- `by_left::Dict{Tuple, OrderedSet{Match}}`: the matches joined from each left match, by
  the sequence numbers of its assertions, which are the rest of a joined match's

The two indexes let a retraction find the matches it removes without searching. Each set
keeps its matches in the order they were added. The initial join node, which has no
inputs, is not indexed.
"""
struct BindingJoinNode <: JoinNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    left::Union{JoinNode, Nothing}
    right::Union{MatchNode, Nothing}
    join_functions::Vector{Function}
    edge_weights::Dict{AbstractNode, Int64}
    by_right::Dict{Int64, OrderedSet{Match}}
    by_left::Dict{Tuple, OrderedSet{Match}}

    function BindingJoinNode(id, successors, matches, left, right, join_functions,
                             edge_weights)
        node = new(id, successors, matches, left, right, join_functions, edge_weights,
                   Dict{Int64, OrderedSet{Match}}(), Dict{Tuple, OrderedSet{Match}}())
        foreach(match -> index_match!(node, match), matches)
        return node
    end
end

"Return the sequence numbers of the assertions of a joined match's left match."
left_key(joined_match::Match) = map(a -> a.seq, Base.tail(joined_match.assertions))

"Return the sequence numbers of the assertions of a left match."
match_key(match::Match) = map(a -> a.seq, match.assertions)

function print_node(io::IO, node::BindingJoinNode; indent="")
    println(io, indent, "Binding join node: $(node.id)")
    print_matches(io, node, indent)
end

"""
    struct ExistentialJoinNode

A join node for an existential precondition, such as `no(<pattern>)`, which binds no
variables for later preconditions.

# Fields
- `id::String`: the identifier of the node
- `successors::Vector{AbstractNode}`: the nodes to which matches are passed
- `matches::OrderedSet{Match}`: the current matches
- `left::Union{JoinNode, Nothing}`: the preceding join node, or nothing
- `right::Union{MatchNode, Nothing}`: the match node, or nothing
- `join_functions::Vector{Function}`: the constraint functions checked for each join
- `edge_weights::Dict{AbstractNode, Int64}`: a weight for each edge to another node
- `existential::Symbol`: the existential, `:no` or `:all`
- `counts::Counts`: the match counts for the existential pattern
"""
struct ExistentialJoinNode <: JoinNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    left::Union{JoinNode, Nothing}
    right::Union{MatchNode, Nothing}
    join_functions::Vector{Function}
    edge_weights::Dict{AbstractNode, Int64}
    existential::Symbol
    counts::Counts
end

function print_node(io::IO, node::ExistentialJoinNode; indent="")
    println(io, indent, "Existential join node: $(node.id)")
    isempty(node.matches) && return
    print_matches(io, node, indent)
    println(io, indent, "  Counts:")
    for (key, value) in node.counts.table
        println(io, indent, "    $key: $value")
    end
end

# RuleNode

"""
    struct RuleNode

The final node for a rule, whose matches are the complete matches of its preconditions.

# Fields
- `id::String`: the identifier of the node
- `successors::Vector{AbstractNode}`: the nodes to which matches are passed
- `matches::OrderedSet{Match}`: the current matches
- `join_node::JoinNode`: the last join node for the rule
- `rule::Rule`: the rule
- `instances::Dict{Match, RuleInstance}`: the rule instance on the agenda for each match,
  so that it can be found without searching the agenda
"""
struct RuleNode <: AbstractNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    join_node::JoinNode
    rule::Rule
    instances::Dict{Match, Any} # Match => RuleInstance, which is defined below
end

"Return a new rule node with no successors, matches, or rule instances."
RuleNode(id::String, join_node::JoinNode, rule::Rule) =
    RuleNode(id, AbstractNode[], OrderedSet{Match}(), join_node, rule, Dict{Match, Any}())

function print_node(io::IO, node::RuleNode; indent="")
    println(io, indent, "Rule node: $(node.id)")
    print_matches(io, node, indent)
end

"""
    print_network(io::IO, node::AbstractNode, indent="")

Print `node` and the nodes that feed it on `io`, indenting each level by two more spaces.
"""
print_network(io::IO, node::MatchNode, indent="") = print_node(io, node; indent)

function print_network(io::IO, node::JoinNode, indent="")
    print_node(io, node; indent)
    isnothing(node.left) || print_network(io, node.left, indent * "  ")
    isnothing(node.right) || print_network(io, node.right, indent * "  ")
end

function print_network(io::IO, node::RuleNode, indent="")
    print_node(io, node; indent)
    print_network(io, node.join_node, indent * "  ")
end

"""
    struct RuleInstance

Represents a rule instance on the agenda.

# Fields
- `rule_node::RuleNode`: the rule node for rule
- `priority::Int64`: the (cached) rule priority
- `key::Int64`: the strategy's sort key, such as the rule's specificity
- `rule::Rule`: the rule of which this is an instance
- `match::Match`: the match that created this instance
- `place::Tuple{Int64, Int64}`: the instance's place in the queue for its priority, which
  is ordered by place, lowest first. It is the sort key, negated if the strategy runs the
  highest key first, and then the instance's sequence number, negated if a new instance
  goes before those with the same key. No two instances have the same place.
"""
struct RuleInstance
    rule_node::RuleNode
    priority::Int64
    key::Int64
    rule::Rule
    match::Match
    place::Tuple{Int64, Int64}
end

function Base.show(io::IO, rule_instance::RuleInstance)
    priority = rule_instance.priority
    key = rule_instance.key
    print(io, "$(rule_instance.rule.name)($priority:$key): $(rule_instance.match)")
end

"Link two nodes in a `predecessor` -> `successor` relation."
function link_nodes(predecessor::AbstractNode, successor::AbstractNode)
    push!(predecessor.successors, successor)
end

"Add a `match` to the `node`, and to its indexes if it has any."
function add_match(match::Match, node::AbstractNode)
    push!(node.matches, match)
    index_match!(node, match)
    return nothing
end

"Remove `match` from the `from` node, and from its indexes if it has any, if it is there."
function remove_match(match::Match, from::AbstractNode)
    delete!(from.matches, match)
    unindex_match!(from, match)
    return nothing
end

"Add `match` to the indexes of `node`. Most nodes have none."
index_match!(::AbstractNode, ::Match) = nothing

index_match!(node::MatchNode, match::Match) =
    (node.by_assertion[only(match.assertions).seq] = match; nothing)

function index_match!(node::BindingJoinNode, match::Match)
    isnothing(node.right) && return nothing # the initial join node
    push!(get!(OrderedSet{Match}, node.by_right, first(match.assertions).seq), match)
    push!(get!(OrderedSet{Match}, node.by_left, left_key(match)), match)
    return nothing
end

"Remove `match` from the indexes of `node`, if it is there."
unindex_match!(::AbstractNode, ::Match) = nothing

# A match node has at most one match for each assertion
unindex_match!(node::MatchNode, match::Match) =
    (delete!(node.by_assertion, only(match.assertions).seq); nothing)

function unindex_match!(node::BindingJoinNode, match::Match)
    isnothing(node.right) && return nothing
    delete_from_bucket!(node.by_right, first(match.assertions).seq, match)
    delete_from_bucket!(node.by_left, left_key(match), match)
    return nothing
end

"Delete `match` from the set for `key` in `index`, and delete the set if it is then empty."
function delete_from_bucket!(index::Dict, key, match::Match)
    bucket = get(index, key, nothing)
    isnothing(bucket) && return nothing
    delete!(bucket, match)
    isempty(bucket) && delete!(index, key)
    return nothing
end

"""
    take_bucket!(index::Dict, key)

Remove the set for `key` from `index` and return it, or an empty tuple if there is none.
The caller can then remove its matches from the node, which no longer changes the set.
"""
take_bucket!(index::Dict, key) = something(pop!(index, key, nothing), ())
