# Fizzbuzz benchmark: the rules of examples/Fizzbuzz.jl without printing, counting to a
# limit, as in the Racket Inference Collection's benchmarks/bench-fizzbuzz.ss.

module FizzbuzzBench

using Retiform

# The limit is a constant in the terminate rule, as it is in Racket, so there is a ruleset
# for each limit: a small one to warm up with and the benchmark's.
const rulesets = Dict{Int, Ruleset}()

for limit in (1_000, 1_000_000)
    @eval begin
        local rules = Ruleset()
        rulesets[$limit] = rules

        @rule (initialize, rules) begin
          =>
            @posit(step(classify))
            @posit(number(1))
        end

        @rule (fizz, rules) begin
            _step = step(classify)
            number(_n:(_n % 3 == 0))
          =>
            @replace(_step, step(increment))
        end

        @rule (buzz, rules) begin
            _step = step(classify)
            number(_n:(_n % 5 == 0))
          =>
            @replace(_step, step(increment))
        end

        @rule (fizzbuzz, rules) begin
            _step = step(classify)
            number(_n:(_n % 3 == 0))
            number(_n:(_n % 5 == 0))
          =>
            @replace(_step, step(increment))
        end

        @rule (number, rules) begin
            _step = step(classify)
            number(_n)
          =>
            @replace(_step, step(increment))
        end

        @rule (increment, rules) begin
            _step = step(increment)
            _number = number(_n)
          =>
            @replace(_number, number(_n + 1))
            @replace(_step, step(classify))
        end

        @rule (terminate, rules, priority = 100) begin
            _step = step(increment)
            _number = number($limit)
          =>
            retract(_number)
            retract(_step)
        end
    end
end

"Count to `limit` (1,000 or 1,000,000), and return the number of rules fired."
function run(limit; strategy = :complexity)
    @inference begin
        set_inference_strategy!(strategy)
        activate(rulesets[limit])
        start_inference()
        current_inference.cycle
    end
end

end # module FizzbuzzBench
