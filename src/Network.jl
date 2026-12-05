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
    AbstractNode

Abstract supertype of the nodes in the matching network: [`MatchNode`](@ref),
[`JoinNode`](@ref), and [`RuleNode`](@ref).

Every node has an `id`, a vector of `successors` to which it passes matches, and an
`OrderedSet` of `matches`, which keeps them in the order they were added.
"""
abstract type AbstractNode end

"Print the contents of `node` on `io`, which defaults to `stdout`, for debugging."
print_node(node::AbstractNode) = print_node(stdout, node)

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
"""
struct MatchNode <: AbstractNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    precondition::Precondition
    match_functions::Vector{Function}
    n::Base.RefValue{Int64}
end

function print_node(io::IO, node::MatchNode)
    println(io, "Match node: $(node.id)")
    println(io, "  n = $(node.n[])")
    if length(node.matches) != 0
        println(io, "  Matches:")
        for (i, match) in enumerate(node.matches)
            println(io, "    $i: $match")
        end
    end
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
"""
struct BindingJoinNode <: JoinNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    left::Union{JoinNode, Nothing}
    right::Union{MatchNode, Nothing}
    join_functions::Vector{Function}
    edge_weights::Dict{AbstractNode, Int64}
end

function print_node(io::IO, node::BindingJoinNode)
    println(io, "Binding join node: $(node.id)")
    if length(node.matches) != 0
        println(io, "  Matches:")
        for (i, match) in enumerate(node.matches)
            println(io, "    $i: $match")
        end
    end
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

function print_node(io::IO, node::ExistentialJoinNode)
    println(io, "Existential join node: $(node.id)")
    if length(node.matches) != 0
        println(io, "  Matches:")
        for (i, match) in enumerate(node.matches)
            println(io, "    $i: $match")
        end
        println(io, "  Counts:")
        for (key, value) in node.counts.table
            println(io, "    $key: $value")
        end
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
"""
struct RuleNode <: AbstractNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    join_node::JoinNode
    rule::Rule
end

function print_node(io::IO, node::RuleNode)
    println(io, "Rule node: $(node.id)")
    if length(node.matches) != 0
        println(io, "  Matches:")
        for (i, match) in enumerate(node.matches)
            println(io, "    $i: $match")
        end
    end
end

"""
    struct RuleInstance

Represents a rule instance on the agenda.

# Fields
- `rule_node::RuleNode`: the rule node for rule
- `priority::Int64`: the (cached) rule priority
- `key::Int64`: the sort key for the priority queue
- `rule::Rule`: the rule of which this is an instance
- `match::Match`: the match that created this instance
"""
struct RuleInstance
    rule_node::RuleNode
    priority::Int64
    key::Int64
    rule::Rule
    match::Match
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

"Add a `match` to the `node`."
function add_match(match::Match, node::AbstractNode)
    push!(node.matches, match)
end

"Remove `match` from the `from` node, if it is there."
function remove_match(match::Match, from::AbstractNode)
    delete!(from.matches, match)
    return nothing
end
