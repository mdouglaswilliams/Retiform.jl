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
    AgendaChange

A change to the agenda: `(:add, rule_instance)` when a rule instance was added, or
`(:remove, rule_instance)` when it was removed. Its priority and place say where it was.
"""
const AgendaChange = Tuple{Symbol, RuleInstance}

"""
    AgendaQueue()

The rule instances of one priority, ordered by their places, which are unique. Adding,
removing, and taking the first instance each take O(log n) time. Iterating over a queue
gives its instances in order.

The instances are kept in a sorted dictionary keyed by place. Its tree then holds only
places, which are bits types, so it can store them inline: a sorted set of the instances
themselves takes about three times the memory.
"""
struct AgendaQueue
    instances::SortedDict{Tuple{Int64, Int64}, RuleInstance, Base.Order.ForwardOrdering}
end

AgendaQueue() = AgendaQueue(SortedDict{Tuple{Int64, Int64}, RuleInstance}())

Base.push!(queue::AgendaQueue, rule_instance::RuleInstance) =
    (queue.instances[rule_instance.place] = rule_instance; queue)
Base.delete!(queue::AgendaQueue, rule_instance::RuleInstance) =
    (delete!(queue.instances, rule_instance.place); queue)
Base.in(rule_instance::RuleInstance, queue::AgendaQueue) =
    get(queue.instances, rule_instance.place, nothing) === rule_instance

"Remove the first rule instance from `queue` and return it."
function Base.popfirst!(queue::AgendaQueue)
    rule_instance = first(queue.instances).second
    delete!(queue.instances, rule_instance.place)
    return rule_instance
end

Base.iterate(queue::AgendaQueue, state...) = iterate(values(queue.instances), state...)
Base.length(queue::AgendaQueue) = length(queue.instances)
Base.isempty(queue::AgendaQueue) = isempty(queue.instances)
Base.eltype(::Type{AgendaQueue}) = RuleInstance

"""
    Inference()

An inference instance represents the state of an inference: its working memory, its rule
network, and its agenda of rule instances.

# Fields
- `trace::Bool`: trace flag (false)
- `next_seq::Int64`: next assertion sequence number (1)
- `working_memory::OrderedDict{Int64, Assertion}`: working memory, by sequence number. As
  sequence numbers only increase, its order is their sorted order.
- `assertion_index::Dict{Fact, Assertion}`: assertion index by fact
- `match_index::Dict{Symbol, Vector{MatchNode}}`: match node index by predicate
- `initial_join::JoinNode`: initial join node for the rule network
- `rule_nodes::Vector{RuleNode}`: list of rule nodes
- `agenda::SortedDict{Int64, AgendaQueue}`: agenda of rule instances by priority, highest
  first. See [`AgendaQueue`](@ref Retiform.AgendaQueue).
- `strategy::Symbol`: agenda ordering strategy (:depth)
- `when_equal::Symbol`: whether a new rule instance goes `:after` or `:before` those of the
  same priority and sort key (:after)
- `next_match_node_seq::UInt16`: next match node id sequence number
- `next_join_node_seq::UInt16`: next join node id sequence number
- `next_rule_node_seq::UInt16`: next rule node id sequence number
- `cycle::Int64`: inference cycle count (0)
- `next_instance_seq::Int64`: next rule instance sequence number, which orders the
  instances for the `:depth` and `:breadth` strategies (1)
- `constraint_error::Union{Nothing, Tuple{Any, Any}}`: the first exception thrown by a
  constraint while matching, and its backtrace, until it is thrown as a
  [`ConstraintError`](@ref) (nothing)
- `agenda_log::Union{Nothing, Vector{AgendaChange}}`: the changes made to the agenda while
  a fact is asserted, so they can be undone if the assertion fails, or nothing when they
  are not being logged (nothing)
- `agenda_log_buffer::Vector{AgendaChange}`: the vector that `agenda_log` is while it is
  logging, reused for each assertion so that one isn't made for each
- `templates::Dict{Symbol, Template}`: the templates of the activated rulesets, by
  predicate, which are applied to asserted facts. See [`Template`](@ref Retiform.Template).
- `goal_index::Dict{Symbol, Vector{MatchNode}}`: the goal match nodes of backward rules, by
  predicate. Facts never reach them, as they are not in `match_index`.
- `goals::OrderedDict{Pattern, Goal}`: the goals posted, by their canonical form (see
  [`canonical_goal`](@ref Retiform.canonical_goal)). Each is held as a
  [`Goal`](@ref Retiform.Goal), with a negative sequence number, so that it can flow
  through the network in a match. Goals last for the rest of the inference.
- `next_goal_seq::Int64`: next goal sequence number, counting down (-1)
- `pending_goals::Vector{Pattern}`: goals waiting to be sent through the network
- `backward_agenda::SortedDict{Int64, AgendaQueue}`: the agenda of backward rule
  instances, which run before any forward rule instance
- `running::Bool`: whether `start_inference` is running rules (false)
- `classes::OrderedDict{Symbol, Vector{Symbol}}`: the direct superclasses of each class of
  the activated rulesets, declared with [`@class`](@ref)
- `class_ancestors::Dict{Symbol, Vector{Symbol}}`: for each predicate with a superclass,
  the predicate followed by all of its superclasses. See
  [`predicate_ancestors`](@ref Retiform.predicate_ancestors).
- `class_descendants::Dict{Symbol, Vector{Symbol}}`: for each predicate with a subclass,
  the predicate followed by all of its subclasses. See
  [`predicate_descendants`](@ref Retiform.predicate_descendants).

You should generally use the [`@inference`](@ref) macro to create a new inference.
"""
mutable struct Inference
    trace::Bool
    next_seq::Int64
    const working_memory::OrderedDict{Int64, Assertion}
    const assertion_index::Dict{Fact, Assertion}
    const match_index::Dict{Symbol, Vector{MatchNode}}
    const initial_join::JoinNode
    const rule_nodes::Vector{RuleNode}
    const agenda::SortedDict{Int64, AgendaQueue, typeof(Base.Order.Reverse)}
    strategy::Symbol
    when_equal::Symbol
    next_match_node_seq::UInt16
    next_join_node_seq::UInt16
    next_rule_node_seq::UInt16
    cycle::Int64
    next_instance_seq::Int64
    constraint_error::Union{Nothing, Tuple{Any, Any}}
    agenda_log::Union{Nothing, Vector{AgendaChange}}
    const agenda_log_buffer::Vector{AgendaChange}
    const templates::Dict{Symbol, Template}
    const goal_index::Dict{Symbol, Vector{MatchNode}}
    const goals::OrderedDict{Pattern, Goal}
    next_goal_seq::Int64
    const pending_goals::Vector{Pattern}
    const backward_agenda::SortedDict{Int64, AgendaQueue, typeof(Base.Order.Reverse)}
    running::Bool
    const classes::OrderedDict{Symbol, Vector{Symbol}}
    const class_ancestors::Dict{Symbol, Vector{Symbol}}
    const class_descendants::Dict{Symbol, Vector{Symbol}}
    Inference() = new(false,
                      1,
                      OrderedDict{Int64, Assertion}(),
                      Dict{Fact, Assertion}(),
                      Dict{Symbol, Vector{MatchNode}}(),
                      BindingJoinNode("J1",
                                      AbstractNode[],
                                      OrderedSet{Match}(),
                                      nothing,
                                      nothing,
                                      Function[],
                                      Dict{AbstractNode, Int64}()),
                      RuleNode[],
                      SortedDict{Int64, AgendaQueue}(Base.Order.Reverse),
                      :depth,
                      :after,
                      UInt16(1),
                      UInt16(2), # J1 is the initial join node
                      UInt16(1),
                      0,
                      1,
                      nothing,
                      nothing,
                      AgendaChange[],
                      Dict{Symbol, Template}(),
                      Dict{Symbol, Vector{MatchNode}}(),
                      OrderedDict{Pattern, Goal}(),
                      -1,
                      Pattern[],
                      SortedDict{Int64, AgendaQueue}(Base.Order.Reverse),
                      false,
                      OrderedDict{Symbol, Vector{Symbol}}(),
                      Dict{Symbol, Vector{Symbol}}(),
                      Dict{Symbol, Vector{Symbol}}())
end

"""
    current_inference

The currently active inference, or `nothing`. Use [`active_inference`](@ref) to get it
and [`current_inference!`](@ref) to set it.
"""
current_inference::Union{Inference, Nothing} = nothing

"Set the current active inference."
function current_inference!(inference::Union{Inference, Nothing})::Nothing
    global current_inference = inference
    return nothing
end

"Return the current active inference, or throw an error if there is none."
function active_inference()::Inference
    isnothing(current_inference) &&
        error("There is no current inference; use @inference to create one")
    return current_inference
end

"The agenda ordering strategies accepted by [`set_inference_strategy!`](@ref)."
const INFERENCE_STRATEGIES = (:depth, :breadth, :random, :complexity, :simplicity, :order)

"""
    set_inference_strategy!(strategy::Symbol, when_equal::Symbol=:after)

Set the agenda ordering strategy of the current inference.

Within a priority, rule instances are ordered by `strategy`, one of
$(join(("`:$s`" for s in INFERENCE_STRATEGIES), ", ")). A new rule instance goes after
those with the same sort key if `when_equal` is `:after`, and before them if it is
`:before`. Throw an `ArgumentError` for any other value.

The strategy applies to rule instances added from then on; those already on the agenda
keep their order.
"""
function set_inference_strategy!(strategy::Symbol, when_equal::Symbol=:after)
    strategy in INFERENCE_STRATEGIES ||
        throw(ArgumentError("Unknown strategy :$strategy; expected one of " *
                            join((":$s" for s in INFERENCE_STRATEGIES), ", ")))
    when_equal in (:after, :before) ||
        throw(ArgumentError("Unknown when_equal :$when_equal; expected :after or :before"))
    inference = active_inference()
    inference.strategy = strategy
    inference.when_equal = when_equal
    return nothing
end

"Return the next assertion sequence number of the current inference, and advance it."
function inference_next_seq!()
    inference = active_inference()
    next_seq = inference.next_seq
    inference.next_seq += 1
    return next_seq
end

"""
    @inference_trace(str)

Print `str` if there is a current inference and its trace flag is set. `str` is only
evaluated when it is printed.
"""
macro inference_trace(str)
    quote
        inference = current_inference
        !isnothing(inference) && inference.trace && println($(esc(str)))
    end
end

"""
    wm([io::IO,] inference::Inference=active_inference(); indent="")

Print the working memory of `inference` on `io`, which defaults to `stdout`.
"""
wm(inference::Inference=active_inference(); indent="") = wm(stdout, inference; indent)

function wm(io::IO, inference::Inference=active_inference(); indent="")
    println(io, indent, "Working Memory: $(length(inference.working_memory)) entries")
    for assertion in values(inference.working_memory)
        println(io, indent, "  f-$(assertion.seq): $(assertion.fact)")
    end
end

"""
    print_agenda([io::IO,] inference::Inference=active_inference(); indent="")

Print the agenda of `inference` on `io`, which defaults to `stdout`. If there are backward
rule instances, their agenda is printed first, as they run before any forward one.
"""
print_agenda(inference::Inference=active_inference(); indent="") =
    print_agenda(stdout, inference; indent)

function print_agenda(io::IO, inference::Inference=active_inference(); indent="")
    all(isempty, values(inference.backward_agenda)) ||
        print_agenda(io, "Backward agenda", inference.backward_agenda, indent)
    print_agenda(io, "Agenda", inference.agenda, indent)
end

"Print one of the agendas of an inference, under `title`."
function print_agenda(io::IO, title::String, agenda::SortedDict, indent::String)
    println(io, indent, "$title: $(length(agenda)) priority levels")
    for queue in values(agenda)
        for instance in queue
            println(io, indent, "  $instance")
        end
    end
end

"""
    inference([io::IO,] inference::Inference=active_inference())

Print the contents of `inference` on `io`, which defaults to `stdout`: its working memory,
agenda, and rule network.
"""
inference(inference::Inference=active_inference()) = Retiform.inference(stdout, inference)

function inference(io::IO, inference::Inference=active_inference())
    println(io, "Inference:")
    wm(io, inference; indent="  ")
    print_agenda(io, inference; indent="  ")
    println(io, "  Rule Network:")
    for rule_node in inference.rule_nodes
        print_network(io, rule_node, "    ")
    end
end

#-------------------------------------------------------------------------------
#
# @inference macro
#
#-------------------------------------------------------------------------------

"""
Return code that evaluates `body` with `inference` as the current inference, and then
restores the previous one, even if `body` throws an error.
"""
function with_inference_expr(inference, body)
    quote
        old_inference = current_inference
        current_inference!($inference)
        try
            $(esc(body))
        finally
            current_inference!(old_inference)
        end
    end
end

"""
    @inference begin
        <body>
    end

Execute the body within a new inference environment, and return its value. This is the
easiest way to ensure a new, clean inference environment.
"""
macro inference(body)
    with_inference_expr(:(Inference()), body)
end

"""
    @inference <inference> begin
        <body>
    end

Execute the body within the specified inference environment, and return its value.
"""
macro inference(inference, body)
    with_inference_expr(esc(inference), body)
end
