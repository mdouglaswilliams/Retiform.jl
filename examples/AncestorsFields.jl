# Ancestor Production System, with named fields
#
# The same search as Ancestors.jl, with facts that name their fields. The templates declare
# the fields of each predicate: a parent who isn't known is left out of a fact, and the
# template gives it the default, nothing.
using RuleEngine

ruleset = Ruleset()

@template ruleset parents(name, mother=nothing, father=nothing)
@template ruleset request(name)

@rule (initialize, ruleset) begin
  =>
    printstyled("Find ancestors using $(current_inference.strategy) strategy.\n", color=:blue)
    println("Please enter the first name of a")
    println("person whose ancestors you would")
    println("like to find:")
    @posit request(name=$(Symbol(readline())))
end

@rule (print_ancestors, ruleset) begin
    _request = request(name=_name)
    _parents = parents(name=_name)
  =>
    for parent in (:mother, :father)
        ancestor = _parents[parent]
        if !isnothing(ancestor)
            println("$ancestor is an ancestor via $_name")
            @posit request(name=$ancestor)
        end
    end
    retract(_request)
end

@rule (remove_request, ruleset, priority = -100) begin
    _request = request(name=_)
  =>
    retract(_request)
end

@facts (ancestor_facts, ruleset) begin
    parents(name=penelope, mother=jessica, father=jeremy)
    parents(name=jessica, mother=mary_elizabeth, father=homer)
    parents(name=jeremy, mother=jenny, father=steven)
    parents(name=steven, mother=loree, father=john)
    parents(name=loree, father=jason)
    parents(name=homer, mother=stephanie)
end

function main()
    @inference begin
        # set_inference_strategy!(:breadth)
        activate(ruleset)
        # graph_network("ancestors.dot", title="Ancestors Rule Network")
        start_inference()
    end
end

# Run only when this file is run as a script, not when it is included
if abspath(PROGRAM_FILE) == @__FILE__
    greet()
    main()
end
