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

using Rules
using Test

@testset "Rules.jl" begin
    @testset "Wildcards and variables" begin
        @test iswildcard(:_)
        @test !iswildcard(:__)
        @test !iswildcard(:_x)
        @test !iswildcard("_")

        @test isdunderwildcard(:__)
        @test !isdunderwildcard(:_)
        @test !isdunderwildcard(:___)
        @test !isdunderwildcard("__")

        for s in (:_x, :_parent, :_x1, :_x_y, :_X, :_α, :_end)
            @test isvariable(s)
        end
        for s in (:_, :__, :___, :__x, :_1, :x, :x_, Symbol(""),
                  Symbol("_ x"), Symbol("_+"), Symbol("_x-y"))
            @test !isvariable(s)
        end
        @test !isvariable("_x")
        @test !isvariable(1)
    end

    @testset "Facts" begin
        @test isfact(Fact(:parent, (:bob, "al", 1, 2.5, true)))
        @test isfact(Fact(:done, ()))
        for s in (:_, :__, :_x)
            @test !isfact(Fact(:parent, (s,)))
            @test !isfact(Fact(s, (:bob,)))
        end
        @test !isfact(Pattern(:parent, (:bob,)))
        @test !isfact(:parent)
        @test string(Fact(:parent, (:bob, :al))) == "parent(bob, al)"
    end

    @testset "Patterns" begin
        @test ispattern(Pattern(:parent, (:bob, :_x, :_, :__, "al", 1)))
        for s in (:_, :__, :_x)
            @test !ispattern(Pattern(s, (:bob,)))
        end
        @test !ispattern(Fact(:parent, (:bob,)))
        @test !ispattern(:parent)
        @test string(Pattern(:parent, (:_x, :al))) == "parent(_x, al)"
    end

    @testset "$T equality and hashing" for T in (Fact, Pattern)
        for (x, y) in ((1, 1.0), (big(1), big(1)), ("a", "a"), (:a, :a))
            @test T(:p, (x,)) == T(:p, (y,))
            @test hash(T(:p, (x,))) == hash(T(:p, (y,)))
            @test length(Set([T(:p, (x,)), T(:p, (y,))])) == 1
        end
        @test T(:p, (1,)) != T(:q, (1,))
        @test T(:p, (1,)) != T(:p, (2,))
        @test T(:p, (1,)) != T(:p, (1, 2))
        @test T(:p, (:a,)) != T(:p, ("a",))

        # As for plain floats, isequal and hash distinguish signed zeros and unify NaNs.
        @test T(:p, (0.0,)) == T(:p, (-0.0,))
        @test !isequal(T(:p, (0.0,)), T(:p, (-0.0,)))
        @test T(:p, (NaN,)) != T(:p, (NaN,))
        for nan in (NaN, -NaN, NaN32)
            @test isequal(T(:p, (NaN,)), T(:p, (nan,)))
            @test hash(T(:p, (NaN,))) == hash(T(:p, (nan,)))
            @test length(Set([T(:p, (NaN,)), T(:p, (nan,))])) == 1
        end
    end

    @test Fact(:p, (1,)) != Pattern(:p, (1,))

    @testset "$T display" for T in (Fact, Pattern, Rules.Pragma)
        @test string(T(:p, ())) == "p()"
        @test string(T(:p, (:al, "al", 1, 2.5, true))) == "p(al, \"al\", 1, 2.5, true)"
    end

    @testset "Assertions" begin
        fact = Fact(:parent, (:bob, :al))
        assertion = Assertion(1, fact)
        @test assertion.seq == 1
        @test assertion.fact == fact
        @test string(assertion) == "f-1"
        @test repr("text/plain", assertion) == "f-1: parent(bob, al)"
        @test_throws ArgumentError Assertion(1, Fact(:parent, (:_x, :al)))
    end

    @testset "Bindings" begin
        x = Rules.extend(Rules.null_bindings, :_x, 1)
        xy = Rules.extend(x, :_y, :al)
        @test isempty(Rules.null_bindings)
        @test !haskey(x, :_y)
        @test xy[:_x] == 1
        @test xy[:_y] == :al
        @test Set(keys(xy)) == Set([:_x, :_y])
        @test xy == Rules.extend(Rules.extend(Rules.Bindings(), :_y, :al), :_x, 1)
        @test_throws KeyError x[:_y]
        @test_throws ArgumentError Rules.extend(x, :_x, 2)
        for s in (:bob, :_, :__)
            @test_throws ArgumentError Rules.extend(x, s, 2)
        end
    end

    @testset "Matches" begin
        a = [Assertion(i, Fact(:p, (i,))) for i in 1:3]
        match(assertions) = Rules.Match(assertions, Rules.null_bindings)
        for suffix in (a[1:0], a[3:3], a[2:3], a)
            @test Rules.issuffix(match(suffix), match(a))
        end
        for other in (a[1:1], a[1:2], a[[1, 3]])
            @test !Rules.issuffix(match(other), match(a))
        end
        @test !Rules.issuffix(match(a), match(a[2:3]))

        bindings = Rules.extend(Rules.null_bindings, :_x, 1)
        @test string(Rules.Match(a[1:2], bindings)) == "([f-1, f-2], {_x=>1(Int64)})"
        @test string(Rules.null_match) == "([], {})"

        # Equal matches are one set entry, whatever order their variables were bound in.
        xy = Rules.extend(bindings, :_y, NaN)
        yx = Rules.extend(Rules.extend(Rules.null_bindings, :_y, NaN), :_x, 1)
        @test match(a) == match(copy(a))
        @test isequal(Rules.Match(a, xy), Rules.Match(a, yx))
        @test length(Set([Rules.Match(a, xy), Rules.Match(a, yx)])) == 1
        @test match(a) != match(a[1:2])
        @test match(a) != match(reverse(a))
        @test match(a) != Rules.Match(a, bindings)

        # A match does not change with the vector it was made from.
        assertions = a[1:2]
        m = match(assertions)
        push!(assertions, a[3])
        @test m == match(a[1:2])
    end

    @testset "Counts" begin
        match(i) = Rules.Match([Assertion(i, Fact(:p, (i,)))], Rules.null_bindings)
        counts = Rules.Counts()
        @test counts[match(1)] == 0
        @test Rules.increment!(counts, match(1)) == 1
        @test Rules.increment!(counts, match(1)) == 2
        @test counts[match(1)] == 2
        @test counts[match(2)] == 0
        @test Rules.decrement!(counts, match(1)) == 1
        @test Rules.decrement!(counts, match(1)) == 0
        @test isempty(counts.table)

        # A failed decrement leaves the count unchanged.
        @test_throws ErrorException Rules.decrement!(counts, match(1))
        @test counts[match(1)] == 0

        Rules.increment!(counts, match(1))
        @test delete!(counts, match(1)) === counts
        @test counts[match(1)] == 0
    end

    @testset "Unify" begin
        unify(p, f, bindings...) = Rules.unify(Pattern(:p, p), Fact(:p, f), bindings...)
        x = Rules.extend(Rules.null_bindings, :_x, :bob)

        # Constants and wildcards match without binding anything.
        for (p, f) in (((), ()), ((:bob, "al", 1), (:bob, "al", 1)), ((1,), (1.0,)),
                       ((NaN,), (NaN,)), ((:_, :_), (:bob, :al)),
                       ((:bob, :__), (:bob, :al, 1)))
            @test unify(p, f) == Rules.null_bindings
        end
        for (p, f) in (((:bob,), (:al,)), ((:bob,), ("bob",)), ((true,), (1,)),
                       ((0.0,), (-0.0,)), ((), (:bob,)), ((:bob,), (:bob, :al)),
                       ((:bob, :al), (:bob,)), ((:bob, :__), (:bob,)))
            @test unify(p, f) === nothing
        end
        @test Rules.unify(Pattern(:p, (:bob,)), Fact(:q, (:bob,))) === nothing

        # Variables are bound once, and must then match their value.
        @test unify((:_x, :al), (:bob, :al)) == x
        @test unify((:_x, :_x), (:bob, :bob)) == x
        @test unify((:_x, :_x), (:bob, :al)) === nothing
        @test unify((:_x, :_x), (1, true)) === nothing
        @test unify((:_x, :_x), (1, 1.0)) !== nothing
        @test unify((:_x, :_y), (:bob, :al), x) == Rules.extend(x, :_y, :al)
        @test unify((:_x,), (:al,), x) === nothing
        @test length(x) == 1

        @test_throws ArgumentError unify((:__, :al), (:bob, :al))
    end

    @testset "Rule DSL" begin
        rules = Rules.Ruleset(:test)
        small(x) = x < 10

        # Constraints and actions can use local functions and variables.
        limit = 3
        Rules.@rule (local_scope, rules, priority = 5 + 5) begin
            p(_x:small(_x), _y > limit)
            =>
            _x + _y + limit
        end
        rule = rules.rules[end]
        precondition = only(rule.preconditions)
        @test rule.name === :local_scope
        @test rule.direction === :forward
        @test rule.priority == 10
        @test precondition.match_pattern == Pattern(:p, (:_x, :_y))
        @test [f(1, 4) for f in precondition.match_functions] == [true, true]
        @test [f(10, 3) for f in precondition.match_functions] == [false, false]
        @test Rules.apply(rule, [1, 4]) == 8

        # Each form of constraint binds the variable and is checked.
        Rules.@rule (forms, rules) begin
            p(_x:_x > 3)
            p(_x:(_x > 3))
            p(_x:_x > 3 && _x < 9)
            p(_x:3 < _x < 9)
            p(3 < _x)
            p(3 < _x < 9)
            p(_x, _x > 3)
            =>
            _x
        end
        for precondition in rules.rules[end].preconditions
            @test all(==(:_x), precondition.match_pattern.arguments)
            f = only(precondition.match_functions)
            @test f(4)
            @test !f(3)
        end
        @test [Rules.count_operators(only(p.clause.match_constraints))
               for p in rules.rules[end].preconditions] == [1, 1, 3, 2, 1, 2, 1]

        # Existential variables are not visible to later clauses or the action.
        Rules.@rule (existential, rules) begin
            no(p(_x, _z))
            q(_x)
            =>
            _x
        end
        @test rules.rules[end].preconditions[1].existential === :no
        @test rules.rules[end].preconditions[2].clause.join_variables == [:_x]
        @test Rules.apply(rules.rules[end], [1]) == 1

        # Join functions take the clause's join variables, including its assertion variable.
        Rules.@rule (joins, rules) begin
            _f = p(_x)
            q(_y > _x)
            r(_z)
            =>
            (_f, _x, _y, _z)
        end
        precondition = rules.rules[end].preconditions[2]
        @test precondition.clause.join_variables == [:_f, :_x, :_y]
        @test isempty(precondition.match_functions)
        @test only(precondition.join_functions)(nothing, 1, 2)
        @test Rules.apply(rules.rules[end], [1, 2, 3, 4]) == (1, 2, 3, 4)

        Rules.@rule (backward, rules) begin
            pragma(priority = 1)
            pragma(other = :value)
            g(_x)
            <=
            p(_x)
            q(_x)
        end
        rule = rules.rules[end]
        @test rule.direction === :backward
        @test [p.goal for p in rule.preconditions] == [true, false, false]
        @test rule.pragmas == IdDict(:priority => 1, :other => :value)
        @test isnothing(rule.action)

        Rules.@facts (initial, rules) begin
            p(bob, "al", 1, -2.5, true)
            p(bob, _)
        end
        @test rules.facts == [Fact(:p, (:bob, "al", 1, -2.5, true)),
                              Fact(:p, (:bob, nothing))]
        @test Assertion(1, rules.facts[2]).fact == rules.facts[2]

        # Anything that is not recognized is an error.
        function expansion_error(expr)
            try
                macroexpand(@__MODULE__, expr)
            catch e
                while e isa LoadError
                    e = e.error
                end
                return e
            end
        end
        for clause in (:(_x > 3), :(!p(_x)), :(_x(bob)), :(p(:bob)), :(p(1 + 1)),
                       :(p(_x:true)), :(p(_a < _x < _b)), :(no(p(_x), q(_x))),
                       :(f = p(_x)), :(pragma(1)), :bob)
            rule = :(Rules.@rule (r, rules) begin
                $clause
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end
        for clause in (:(p(_x)), :(p(1 + 1)), :(p(:bob)), :bob)
            facts = :(Rules.@facts (f, rules) begin
                $clause
            end)
            @test expansion_error(facts) isa ArgumentError
        end
    end

    @testset "Network" begin
        rules = Rules.Ruleset(:network)
        Rules.@rule (r, rules) begin
            p(_x > 1)
            =>
            _x
        end
        rule = only(rules.rules)
        precondition = only(rule.preconditions)
        match(i) = Rules.Match([Assertion(i, Fact(:p, (i,)))],
                               Rules.extend(Rules.null_bindings, :_x, i))
        matches() = Rules.OrderedSet{Rules.Match}()
        nodes() = Rules.AbstractNode[]
        weights() = Dict{Rules.AbstractNode, Int64}()

        match_node = Rules.MatchNode("m1", nodes(), matches(), precondition,
                                     precondition.match_functions, Ref(0))
        join_node = Rules.BindingJoinNode("j1", nodes(), matches(), nothing, match_node,
                                          Function[], weights())
        existential_node = Rules.ExistentialJoinNode("e1", nodes(), matches(), join_node,
                                                     match_node, Function[], weights(),
                                                     :no, Rules.Counts())
        rule_node = Rules.RuleNode("r1", nodes(), matches(), join_node, rule)

        Rules.link_nodes(match_node, join_node)
        Rules.link_nodes(join_node, rule_node)
        @test only(match_node.successors) === join_node
        @test only(join_node.successors) === rule_node

        # Matches are kept once each, in the order they were added, and are removed by value.
        for i in (3, 1, 3, 2)
            Rules.add_match(match(i), match_node)
        end
        @test collect(match_node.matches) == [match(3), match(1), match(2)]
        Rules.remove_match(match(1), match_node)
        Rules.remove_match(match(4), match_node)
        @test collect(match_node.matches) == [match(3), match(2)]

        match_node.n[] += 1
        @test sprint(Rules.print_node, match_node) ==
              "Match node: m1\n  n = 1\n  Matches:\n" *
              "    1: ([f-3], {_x=>3(Int64)})\n    2: ([f-2], {_x=>2(Int64)})\n"
        @test sprint(Rules.print_node, join_node) == "Binding join node: j1\n"
        Rules.add_match(match(2), existential_node)
        Rules.increment!(existential_node.counts, match(2))
        @test sprint(Rules.print_node, existential_node) ==
              "Existential join node: e1\n  Matches:\n    1: ([f-2], {_x=>2(Int64)})\n" *
              "  Counts:\n    ([f-2], {_x=>2(Int64)}): 1\n"
        @test sprint(Rules.print_node, rule_node) == "Rule node: r1\n"

        instance = Rules.RuleInstance(rule_node, rule.priority, 7, rule, match(2))
        @test string(instance) == "r(0:7): ([f-2], {_x=>2(Int64)})"
    end

    @testset "Inference" begin
        @test isnothing(Rules.current_inference)
        @test_throws ErrorException Rules.inference_next_seq!()

        # @inference makes a new current inference, returns the body's value, and restores
        # the previous inference even when the body throws an error.
        outer = Rules.@inference begin
            inference = Rules.active_inference()
            @test Rules.inference_next_seq!() == 1
            @test Rules.inference_next_seq!() == 2
            Rules.@inference begin
                @test Rules.active_inference() !== inference
                @test Rules.inference_next_seq!() == 1
            end
            @test_throws DomainError Rules.@inference throw(DomainError(0))
            @test Rules.active_inference() === inference
            inference
        end
        @test outer isa Rules.Inference
        @test outer.next_seq == 3
        @test isnothing(Rules.current_inference)

        # @inference can also use a given inference.
        @test Rules.@inference(outer, Rules.inference_next_seq!()) == 3
        Rules.@inference outer begin
            Rules.set_inference_strategy!(:breadth)
            @test (outer.strategy, outer.when_equal) == (:breadth, :after)
        end
        @test isnothing(Rules.current_inference)

        # Trace output is only evaluated and printed when the trace flag is set.
        function trace_output(trace)
            mktemp() do path, io
                redirect_stdout(io) do
                    Rules.@inference begin
                        Rules.active_inference().trace = trace
                        Rules.@inference_trace "cycle $(1 + 1)"
                    end
                end
                close(io)
                read(path, String)
            end
        end
        @test trace_output(true) == "cycle 2\n"
        @test trace_output(false) == ""

        # Printing
        inference = Rules.Inference()
        for i in 1:2
            inference.working_memory[i] = Assertion(i, Fact(:p, (i,)))
        end
        rules = Rules.Ruleset(:printing)
        Rules.@rule (r, rules) begin
            p(_x)
            =>
            _x
        end
        rule = only(rules.rules)
        precondition = only(rule.preconditions)
        match = Rules.Match([inference.working_memory[1]],
                            Rules.extend(Rules.null_bindings, :_x, 1))
        match_node = Rules.MatchNode("M1", Rules.AbstractNode[], Rules.OrderedSet([match]),
                                     precondition, precondition.match_functions, Ref(1))
        join_node = Rules.BindingJoinNode("J2", Rules.AbstractNode[],
                                          Rules.OrderedSet{Rules.Match}(),
                                          inference.initial_join, match_node, Function[],
                                          Dict{Rules.AbstractNode, Int64}())
        rule_node = Rules.RuleNode("R1", Rules.AbstractNode[], Rules.OrderedSet([match]),
                                   join_node, rule)
        push!(inference.rule_nodes, rule_node)
        inference.agenda[0] = [Rules.RuleInstance(rule_node, 0, 1, rule, match)]
        @test sprint(Rules.inference, inference) == """
            Inference:
              Working Memory: 2 entries
                f-1: p(1)
                f-2: p(2)
              Agenda: 1 priority levels
                r(0:1): ([f-1], {_x=>1(Int64)})
              Rule Network:
                Rule node: R1
                  Matches:
                    1: ([f-1], {_x=>1(Int64)})
                  Binding join node: J2
                    Binding join node: J1
                    Match node: M1
                      n = 1
                      Matches:
                        1: ([f-1], {_x=>1(Int64)})
            """
        @test sprint(Rules.wm, inference) ==
              "Working Memory: 2 entries\n  f-1: p(1)\n  f-2: p(2)\n"
    end
end
