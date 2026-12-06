# Ancestor Production System
using RuleEngine

ruleset = Ruleset()

@rule (initialize, ruleset) begin
  =>
    printstyled("Find ancestors using $(current_inference.strategy) strategy.\n", color=:blue)
    println("Please enter the first name of a")
    println("person whose ancestors you would")
    println("like to find:")
    @posit request($(Symbol(readline())))
end

@rule (print_ancestors, ruleset) begin
    _request = request(_name)
    parents(_name, _mother, _father)
  =>
    if !isnothing(_mother)
        println("$_mother is an ancestor via $_name")
        @posit request(_mother)
    end
    if !isnothing(_father)
        println("$_father is an ancestor via $_name")
        @posit request(_father)
    end
    retract(_request)
end

@rule (remove_request, ruleset, priority = -100) begin
    _request = request(_)
  =>
    retract(_request)
end

@facts (ancestor_facts, ruleset) begin
    parents(penelope, jessica, jeremy)
    parents(jessica, mary_elizabeth, homer)
    parents(jeremy, jenny, steven)
    parents(steven, loree, john)
    parents(loree, _, jason)
    parents(homer, stephanie, _)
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
