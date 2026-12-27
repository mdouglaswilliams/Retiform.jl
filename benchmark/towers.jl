# Towers of Hanoi benchmark: the rules of examples/Towers.jl without printing, as in the
# Racket Inference Collection's benchmarks/bench-towers.ss.

module TowersBench

using Retiform

towers_rules = Ruleset()

@rule (rule_1, towers_rules, priority = 100) begin
    all(ring(_, right))
  =>
    succeed()
end

@rule (rule_2, towers_rules) begin
    no(move(__))
    ring(_size, _peg !== :right)
    no(ring(_size_1 > _size, _peg_1 !== :right))
  =>
    @posit(move(_size, _peg, right))
end

@rule (rule_3, towers_rules) begin
    _move = move(_size, _from, _to)
    _ring = ring(_size, _from)
    no(ring(_size_1 < _size, _from))
    no(ring(_size_2 < _size, _to))
  =>
    @replace(_ring, ring(_size, _to))
    retract(_move)
end

@rule (rule_4, towers_rules) begin
    _move = move(_size, _from, _to)
    peg(_other:(_other !== _from && _other !== _to))
    ring(_size_1 < _size, _peg_1 !== _other)
    no(ring(_size_2:(_size_1 < _size_2 < _size), _peg_2 !== _other))
  =>
    @replace(_move, move(_size_1, _peg_1, _other))
end

@facts (pegs, towers_rules) begin
    peg(left)
    peg(middle)
    peg(right)
end

"Solve the Towers of Hanoi with `n` rings, and return the number of rules fired."
function run(n)
    @inference begin
        activate(towers_rules)
        for i in 1:n
            @posit(ring($i, left))
        end
        start_inference()
        current_inference.cycle
    end
end

end # module TowersBench
