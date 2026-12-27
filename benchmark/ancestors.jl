# Ancestors benchmark: the rules of examples/Ancestors.jl without printing or input, run
# many times, as in the Racket Inference Collection's benchmarks/bench-ancestors.ss.

module AncestorsBench

using Retiform

ancestors_rules = Ruleset()

@rule (print_ancestors, ancestors_rules) begin
    _request = request(_name)
    parents(_name, _mother, _father)
  =>
    retract(_request)
    if !isnothing(_mother)
        @posit request(_mother)
    end
    if !isnothing(_father)
        @posit request(_father)
    end
end

@rule (remove_request, ancestors_rules, priority = -100) begin
    _request = request(_)
  =>
    retract(_request)
end

@facts (ancestor_facts, ancestors_rules) begin
    parents(penelope, jessica, jeremy)
    parents(jessica, mary_elizabeth, homer)
    parents(jeremy, jenny, steven)
    parents(steven, loree, john)
    parents(loree, _, jason)
    parents(homer, stephanie, _)
end

"Find penelope's ancestors once, and return the number of rules fired."
function find_ancestors()
    @inference begin
        activate(ancestors_rules)
        @posit request(penelope)
        start_inference()
        current_inference.cycle
    end
end

"Find penelope's ancestors `n` times, and return the number of rules fired in all."
run(n) = sum(_ -> find_ancestors(), 1:n)

end # module AncestorsBench
