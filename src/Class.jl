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

# ------------------------------------------------------------------------------
#
# Classes
#
# A class is a predicate, and its superclasses are other predicates. A fact matches the
# patterns of its predicate's superclasses as well as its own, and a goal reaches the
# backward rules of its predicate's subclasses as well as its own.
#
# ------------------------------------------------------------------------------

"""
    addClass!(ruleset::Ruleset, predicate::Symbol, superclasses::Vector{Symbol})

Add `superclasses` to the direct superclasses of `predicate` in the ruleset, after those it
already has.
"""
function addClass!(ruleset::Ruleset, predicate::Symbol, superclasses::Vector{Symbol})
    current = get!(Vector{Symbol}, ruleset.classes, predicate)
    for superclass in superclasses
        superclass in current || push!(current, superclass)
    end
    return nothing
end

"Return `true` if `x` can name a class: it is an identifier that is not a wildcard or variable."
isclassname(x) = x isa Symbol && Base.isidentifier(x) && isfieldname(x)

"""
    @class <ruleset> <predicate> (<superclass>, ...)

Declare the direct superclasses of a predicate, as in `@class rules mother (parent)` or
`@class rules person (agent, named)`. `@class rules ancestor ()` declares a class with no
superclass, which is optional. The ruleset is evaluated, but the names are not.

When the ruleset is activated:

- A fact matches the patterns of every superclass of its predicate, through any number of
  steps, as well as those of its own predicate. Under `@class rules mother (parent)` and
  `@class rules parent (ancestor)`, the fact `mother(milton, margaret)` matches
  `parent(_c, _p)` and `ancestor(_c, _a)`, and the rules that match it see the `mother`
  fact. It must still fit the pattern: have its arity, or the fields it names.
- A goal reaches the backward rules of every subclass of its predicate, as well as those of
  its own. The goal `ancestor(milton, _a)` is proved by a backward rule for `mother(_c, _m)`,
  as the fact it proves matches the goal. A goal for `mother` is not proved by a backward
  rule for `parent`.

Declarations add up: a second `@class` for a predicate, in the same ruleset or another,
adds its superclasses to those it already has. Rulesets can be activated in any order, and
after facts have been asserted: the facts in working memory, and the goals posted, are then
matched against the rules of the classes they have just joined. Templates are not
inherited.

`activate` throws an `ArgumentError`, and changes nothing, if a class would be its own
superclass.
"""
macro class(ruleset, predicate, superclasses=nothing)
    isclassname(predicate) ||
        throw(ArgumentError("Expected a class name such as mother, given $predicate"))
    isnothing(superclasses) &&
        throw(ArgumentError("Expected superclasses such as (parent) or () for $predicate"))
    names = Meta.isexpr(superclasses, :tuple) ? superclasses.args : Any[superclasses]
    all(isclassname, names) ||
        throw(ArgumentError("Expected superclasses such as (parent) or (agent, named), " *
                            "given $superclasses"))
    predicate in names &&
        throw(ArgumentError("The class $predicate cannot be its own superclass"))
    quote
        addClass!($(esc(ruleset)), $(QuoteNode(predicate)), $(Symbol[names...]))
    end
end

"""
    predicate_ancestors(inference::Inference, predicate::Symbol)

Return `predicate` followed by all of its superclasses in the inference, each once. A
predicate without a superclass gives the tuple `(predicate,)`.
"""
predicate_ancestors(inference::Inference, predicate::Symbol) =
    get(inference.class_ancestors, predicate, (predicate,))

"""
    predicate_descendants(inference::Inference, predicate::Symbol)

Return `predicate` followed by all of its subclasses in the inference, each once. A
predicate without a subclass gives the tuple `(predicate,)`.
"""
predicate_descendants(inference::Inference, predicate::Symbol) =
    get(inference.class_descendants, predicate, (predicate,))

"""
    is_subclass(inference::Inference, sub::Symbol, super::Symbol)::Bool
    is_subclass(sub::Symbol, super::Symbol)::Bool

Return `true` if `sub` is `super` or one of its subclasses, in the inference or the current
inference. Without a current inference, a predicate is only a subclass of itself.
"""
function is_subclass(inference::Inference, sub::Symbol, super::Symbol)::Bool
    sub === super && return true
    ancestors = get(inference.class_ancestors, sub, nothing)
    return !isnothing(ancestors) && super in ancestors
end

function is_subclass(sub::Symbol, super::Symbol)::Bool
    sub === super && return true
    inference = current_inference
    return !isnothing(inference) && is_subclass(inference, sub, super)
end

"""
    class_closures(graph::AbstractDict{Symbol, Vector{Symbol}})::Dict{Symbol, Vector{Symbol}}

Return, for each predicate with an edge in `graph`, the predicate followed by every
predicate it reaches, each once, breadth first. Throw an `ArgumentError` if a predicate
reaches itself.
"""
function class_closures(graph::AbstractDict{Symbol, Vector{Symbol}})::Dict{Symbol, Vector{Symbol}}
    closures = Dict{Symbol, Vector{Symbol}}()
    for (predicate, next) in graph
        isempty(next) && continue
        closure = [predicate]
        i = 1
        while i <= length(closure)
            for reached in get(graph, closure[i], Symbol[])
                reached === predicate &&
                    throw(ArgumentError("The class $predicate would be its own superclass"))
                reached in closure || push!(closure, reached)
            end
            i += 1
        end
        closures[predicate] = closure
    end
    return closures
end

"""
    merge_classes!(inference::Inference, ruleset::Ruleset)

Add the classes of the ruleset to those of the inference, and work out again which
predicates are the superclasses and subclasses of each. Throw an `ArgumentError`, and
change nothing, if a class would be its own superclass.

Return `nothing` if the ruleset declares no classes. Otherwise return two dictionaries:
the superclasses each predicate has gained, and the subclasses each has gained. See
[`match_new_classes!`](@ref Retiform.match_new_classes!).
"""
function merge_classes!(inference::Inference, ruleset::Ruleset)
    isempty(ruleset.classes) && return nothing
    # The classes of the inference with those of the ruleset
    classes = OrderedDict{Symbol, Vector{Symbol}}(predicate => copy(superclasses)
                                                  for (predicate, superclasses)
                                                  in inference.classes)
    for (predicate, superclasses) in ruleset.classes
        current = get!(Vector{Symbol}, classes, predicate)
        for superclass in superclasses
            superclass in current || push!(current, superclass)
        end
    end
    ancestors = class_closures(classes)
    subclasses = OrderedDict{Symbol, Vector{Symbol}}()
    for (predicate, superclasses) in classes, superclass in superclasses
        push!(get!(Vector{Symbol}, subclasses, superclass), predicate)
    end
    descendants = class_closures(subclasses)
    # What each predicate has gained
    gained_ancestors = gained_classes(ancestors, inference.class_ancestors)
    gained_descendants = gained_classes(descendants, inference.class_descendants)
    # Keep them
    empty!(inference.classes)
    merge!(inference.classes, classes)
    empty!(inference.class_ancestors)
    merge!(inference.class_ancestors, ancestors)
    empty!(inference.class_descendants)
    merge!(inference.class_descendants, descendants)
    return gained_ancestors, gained_descendants
end

"""
    gained_classes(new::Dict{Symbol, Vector{Symbol}}, old::Dict{Symbol, Vector{Symbol}})

Return, for each predicate whose closure in `new` has predicates that its closure in `old`
does not, those predicates. A predicate not in `old` has only itself.
"""
function gained_classes(new::Dict{Symbol, Vector{Symbol}}, old::Dict{Symbol, Vector{Symbol}})
    gained = Dict{Symbol, Vector{Symbol}}()
    for (predicate, closure) in new
        before = get(old, predicate, (predicate,))
        added = [p for p in closure if !(p in before)]
        isempty(added) || (gained[predicate] = added)
    end
    return gained
end

"""
    match_new_classes!(inference::Inference,
                       gained_ancestors::Dict{Symbol, Vector{Symbol}},
                       gained_descendants::Dict{Symbol, Vector{Symbol}})

Bring the rule network up to date with classes that have just been merged, as returned by
[`merge_classes!`](@ref Retiform.merge_classes!):

1. Match each fact in working memory against the match nodes of the superclasses its
   predicate has gained
2. Match each goal posted against the goal match nodes of the subclasses its predicate has
   gained
3. Request goals for the left matches waiting on a predicate that has gained subclasses,
   whose backward rules may now prove them
"""
function match_new_classes!(inference::Inference,
                            gained_ancestors::Dict{Symbol, Vector{Symbol}},
                            gained_descendants::Dict{Symbol, Vector{Symbol}})
    for assertion in collect(values(inference.working_memory))
        added = get(gained_ancestors, assertion.fact.predicate, nothing)
        isnothing(added) && continue
        for predicate in added, match_node in get(inference.match_index, predicate, ())
            match_assertion(match_node, assertion)
        end
    end
    for goal in collect(values(inference.goals))
        added = get(gained_descendants, goal.pattern.predicate, nothing)
        isnothing(added) && continue
        for predicate in added, match_node in collect(get(inference.goal_index, predicate, ()))
            match_goal(match_node, goal)
        end
    end
    for predicate in keys(gained_descendants)
        request_goals!(predicate)
    end
    return nothing
end
