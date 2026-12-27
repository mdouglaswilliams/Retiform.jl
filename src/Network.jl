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
  assertion, or of its goal in a goal match node, so that a retraction finds it without
  searching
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
        by_assertion = Dict{Int64, Match}(right_seq(m) => m for m in matches)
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
    Bucket

The matches an index holds for one key, in the order they were added and each once: a
vector while there are at most [`SMALL_BUCKET`](@ref Retiform.SMALL_BUCKET) of them, and an
ordered set past that.

Most buckets hold one match or a few, and a vector of them is much cheaper to make, and to
search, than a set, which hashes every match. A set keeps removing a match cheap in the
large buckets that a join with no key variables, or one that joins a match with many others,
can have.
"""
const Bucket = Union{Vector{Match}, OrderedSet{Match}}

"The most matches a [`Bucket`](@ref Retiform.Bucket) holds as a vector."
const SMALL_BUCKET = 8

"Add `match` to the bucket for `key` in `index`, if it isn't there already."
function add_to_bucket!(index::Dict{K, Bucket}, key, match::Match) where {K}
    bucket = get(index, key, nothing)
    if isnothing(bucket)
        index[key] = Match[match]
    elseif bucket isa Vector{Match}
        any(m -> isequal(m, match), bucket) && return nothing
        if length(bucket) < SMALL_BUCKET
            push!(bucket, match)
        else
            set = OrderedSet{Match}(bucket)
            push!(set, match)
            index[key] = set
        end
    else
        push!(bucket, match)
    end
    return nothing
end

"""
    struct JoinMemory

A join node's own record of its inputs, indexed for joining: its left matches and its
right matches, each by the values of the join's key variables, the variables that both
sides bind. A match can only join with those that have the same key, so it is compared with
one bucket rather than every match on the other side.

Values that [`samevalue`](@ref Retiform.samevalue) finds the same are `isequal`, so they
have the same key. The converse is not true, as for `true` and `1`, so a join must still
compare the matches. With no key variables, every match has the key `()`.

Each [`Bucket`](@ref Retiform.Bucket) keeps its matches in the order they arrived, which is
the order of the input node's matches, so matches are joined in the same order as without
the index.

# Fields
- `key_variables::Vector{Symbol}`: the variables bound on both sides
- `left::Dict{Tuple, Bucket}`: the left matches, by key
- `right::Dict{Tuple, Bucket}`: the right matches, by key

It is mutable, though its fields are not, so that a node holds a reference to it. The
engine often reads it through a variable of abstract type, which would copy an immutable
one to the heap each time.
"""
mutable struct JoinMemory
    const key_variables::Vector{Symbol}
    const left::Dict{Tuple, Bucket}
    const right::Dict{Tuple, Bucket}
end

"""
    JoinMemory(left::Union{JoinNode, Nothing}, right::Union{MatchNode, Nothing})

Return the memory for a new join node with these inputs, holding the right node's current
matches. The left matches are added as they are passed to the node.
"""
function JoinMemory(left::Union{JoinNode, Nothing}, right::Union{MatchNode, Nothing})
    variables = isnothing(right) ? Symbol[] :
                intersect(right.precondition.clause.match_variables, bound_variables(left))
    memory = JoinMemory(variables, Dict{Tuple, Bucket}(), Dict{Tuple, Bucket}())
    isnothing(right) || foreach(match -> remember!(memory.right, memory, match), right.matches)
    return memory
end

"""
Return the key of `match` in `memory`: the values of its key variables. The usual cases, no
key variables or one, are built directly, which is faster than building any tuple.
"""
function join_key(memory::JoinMemory, match::Match)
    variables = memory.key_variables
    n = length(variables)
    n == 0 && return ()
    n == 1 && return (match.bindings[variables[1]],)
    return Tuple(match.bindings[v] for v in variables)
end

"Add `match` to its bucket in `side`, the left or right index of `memory`."
remember!(side::Dict, memory::JoinMemory, match::Match) =
    add_to_bucket!(side, join_key(memory, match), match)

"Remove `match` from its bucket in `side`, the left or right index of `memory`."
forget!(side::Dict, memory::JoinMemory, match::Match) =
    delete_from_bucket!(side, join_key(memory, match), match)

"""
Return the matches in `side`, the left or right index of `memory`, that may join with
`match`, which comes from the other side: those with its key.
"""
candidates(side::Dict, memory::JoinMemory, match::Match) =
    get(side, join_key(memory, match), ())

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
- `by_right::Dict{Int64, Bucket}`: the matches joined from each right match, by
  the sequence number of its assertion or goal, which is the first element of a joined
  match (see [`right_seq`](@ref Retiform.right_seq))
- `by_left::Dict{Vector{Int64}, Bucket}`: the matches joined from each left
  match, by the sequence numbers of its elements, which are the rest of a joined match's
  elements
- `memory::JoinMemory`: the node's inputs, indexed for joining

The two indexes let a retraction find the matches it removes without searching. Each
[`Bucket`](@ref Retiform.Bucket) keeps its matches in the order they were added. The initial join node, which has no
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
    by_right::Dict{Int64, Bucket}
    by_left::Dict{Vector{Int64}, Bucket}
    memory::JoinMemory

    function BindingJoinNode(id, successors, matches, left, right, join_functions,
                             edge_weights)
        node = new(id, successors, matches, left, right, join_functions, edge_weights,
                   Dict{Int64, Bucket}(),
                   Dict{Vector{Int64}, Bucket}(),
                   JoinMemory(left, right))
        foreach(match -> index_match!(node, match), matches)
        return node
    end
end

# The keys are vectors rather than tuples: a match's assertions are a tuple whose length is
# not known, so taking its tail or mapping over it is slow.

# A match's goal, if it has one, counts as its last element. A backward rule's goal match is
# the right match of the rule's first join, whose left match is the null match, so a joined
# match is still its right match's element followed by its left match's elements.

"""
    right_seq(match::Match)

Return the sequence number of a match's first element: its first assertion, or its goal if
it has no assertions. For a match node's match, this is its one assertion or goal; for a
joined match, it is that of the right match it was joined from.
"""
right_seq(match::Match) =
    isempty(match.assertions) ? something(match.goal).seq : first(match.assertions).seq

"Append the sequence number of a match's goal, if it has one, to a key."
with_goal(key::Vector{Int64}, match::Match) =
    isnothing(match.goal) ? key : push!(key, match.goal.seq)

"Return the sequence numbers of the elements of a joined match's left match."
left_key(joined_match::Match) = isempty(joined_match.assertions) ? Int64[] :
    with_goal(Int64[joined_match.assertions[i].seq
                    for i in 2:length(joined_match.assertions)], joined_match)

"Return the sequence numbers of the elements of a left match."
match_key(match::Match) =
    with_goal(Int64[match.assertions[i].seq for i in eachindex(match.assertions)], match)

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
- `existential::Symbol`: the existential, `:no`, `:any`, `:all`, or `:notall`
- `counts::Counts`: the match counts for the existential pattern
- `memory::JoinMemory`: the node's inputs, indexed for joining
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
    memory::JoinMemory

    ExistentialJoinNode(id, successors, matches, left, right, join_functions, edge_weights,
                        existential, counts) =
        new(id, successors, matches, left, right, join_functions, edge_weights,
            existential, counts, JoinMemory(left, right))
end

"""
    bound_variables(node::Union{JoinNode, Nothing})

Return the variables bound in the matches of a join node. A binding join node adds those of
its match node to those of the node before it. An existential join node passes on the
matches of the node before it, so it binds no more, and so does a join with a goal match
node, whose matches bind only the variables the goal fixes.
"""
bound_variables(::Nothing) = Symbol[]
bound_variables(node::BindingJoinNode) =
    isnothing(node.right) ? Symbol[] :
    # A goal match leaves unbound the variables of the rule's goal that the goal does not
    # fix, so a goal match node binds none for sure
    node.right.precondition.goal ? bound_variables(node.left) :
    union(bound_variables(node.left), node.right.precondition.clause.match_variables)
bound_variables(node::ExistentialJoinNode) = bound_variables(node.left)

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
- `instances::Dict{Match, Any}`: the rule instance on the agenda for each match, so that
  it can be found without searching the agenda. The values are `RuleInstance`s, which is
  defined after `RuleNode`.
- `spent::Dict{Fact, Vector{Match}}`: for a backward rule, the matches of its instances
  that have run, by the fact each proved. Once their fact has been retracted, those that
  still hold go back on the agenda when a goal that matches the fact is sent again, so
  that it can be proved again; see [`reprove!`](@ref Retiform.reprove!).
"""
struct RuleNode <: AbstractNode
    id::String
    successors::Vector{AbstractNode}
    matches::OrderedSet{Match}
    join_node::JoinNode
    rule::Rule
    instances::Dict{Match, Any} # Match => RuleInstance, which is defined below
    spent::Dict{Fact, Vector{Match}}
end

"Return a new rule node with no successors, matches, rule instances, or spent matches."
RuleNode(id::String, join_node::JoinNode, rule::Rule) =
    RuleNode(id, AbstractNode[], OrderedSet{Match}(), join_node, rule, Dict{Match, Any}(),
             Dict{Fact, Vector{Match}}())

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

# A match node also adds the match to the right memory of each join node it feeds, before
# any of them is passed the match. A join node can then be passed a left match, by an
# earlier one, while the match node is passing on this match, and still find it.
function index_match!(node::MatchNode, match::Match)
    node.by_assertion[right_seq(match)] = match
    for successor in node.successors
        remember_right!(successor, match)
    end
    return nothing
end

# Function barriers: a successor's type is abstract, so it is dispatched on once, and the
# memory is then used with its type known
remember_right!(node::JoinNode, match::Match) =
    remember!(node.memory.right, node.memory, match)
forget_right!(node::JoinNode, match::Match) = forget!(node.memory.right, node.memory, match)

function index_match!(node::BindingJoinNode, match::Match)
    isnothing(node.right) && return nothing # the initial join node
    add_to_bucket!(node.by_right, right_seq(match), match)
    add_to_bucket!(node.by_left, left_key(match), match)
    return nothing
end

"Remove `match` from the indexes of `node`, if it is there."
unindex_match!(::AbstractNode, ::Match) = nothing

# A match node has at most one match for each assertion. It also removes the match from the
# right memory of each join node it feeds, before any of them is passed the removal, so that
# none can join with it again meanwhile.
function unindex_match!(node::MatchNode, match::Match)
    delete!(node.by_assertion, right_seq(match))
    for successor in node.successors
        forget_right!(successor, match)
    end
    return nothing
end

function unindex_match!(node::BindingJoinNode, match::Match)
    isnothing(node.right) && return nothing
    delete_from_bucket!(node.by_right, right_seq(match), match)
    delete_from_bucket!(node.by_left, left_key(match), match)
    return nothing
end

"""
Delete `match` from the bucket for `key` in `index`, keeping the others in order, and
delete the bucket if it is then empty.
"""
function delete_from_bucket!(index::Dict{K, Bucket}, key, match::Match) where {K}
    bucket = get(index, key, nothing)
    isnothing(bucket) && return nothing
    if bucket isa Vector{Match}
        i = findfirst(m -> isequal(m, match), bucket)
        isnothing(i) || deleteat!(bucket, i)
    else
        delete!(bucket, match)
    end
    isempty(bucket) && delete!(index, key)
    return nothing
end

"""
    take_bucket!(index::Dict, key)

Remove the bucket for `key` from `index` and return it, or an empty tuple if there is none.
The caller can then remove its matches from the node, which no longer changes the bucket.
"""
take_bucket!(index::Dict, key) = something(pop!(index, key, nothing), ())
