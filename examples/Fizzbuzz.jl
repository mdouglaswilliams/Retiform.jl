using RuleEngine

fizzbuzz_ruleset = Ruleset()

# Initialize

@rule (initialize, fizzbuzz_ruleset) begin
  =>
    @posit(step(classify))
    @posit(number(1))
end

# Classify and print

@rule (fizz, fizzbuzz_ruleset) begin
    _step = step(classify)
    number(_n:(_n % 3 === 0))
  =>
    println("FIZZ")
    @replace(_step, step(increment))
end

@rule (buzz, fizzbuzz_ruleset) begin
    _step = step(classify)
    number(_n:(_n % 5 === 0))
  =>
    println("BUZZ")
    @replace(_step, step(increment))
end

@rule (fizzbuzz, fizzbuzz_ruleset) begin
    _step = step(classify)
    number(_n:(_n % 3 === 0))
    number(_n:(_n % 5 === 0))
    =>
    println("FIZZBUZZ")
    @replace(_step, step(increment))
end

@rule (number, fizzbuzz_ruleset) begin
    _step = step(classify)
    number(_n)
  =>
    println(_n)
    @replace(_step, step(increment))
end

# Increment and terminate

@rule (increment, fizzbuzz_ruleset) begin
    _step = step(increment)
    _number = number(_n)
  =>
    @replace(_number, number(_n + 1))
    @replace(_step, step(classify))
end

@rule (terminate, fizzbuzz_ruleset, priority = 100) begin
    _step = step(increment)
    _number = number(100)
  =>
    retract(_number)
    retract(_step)
end

function main(strategy = :complexity)
    @inference begin
        println("Fizz Buzz Production System")
        @show strategy
        set_inference_strategy!(strategy)
        activate(fizzbuzz_ruleset)
        # graph_network("fizzbuzz.dot")
        start_inference()
    end
end

# Run only when this file is run as a script, not when it is included
if abspath(PROGRAM_FILE) == @__FILE__
    greet()
    main()
end