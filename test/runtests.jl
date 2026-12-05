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
using Random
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
        @test ispattern(Pattern(:parent, (:bob, :_x, :_, "al", 1, :__)))
        @test ispattern(Pattern(:parent, (:__,)))
        # __ can only be last
        @test !ispattern(Pattern(:parent, (:__, :bob)))
        @test !ispattern(Pattern(:parent, (:bob, :__, :__)))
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

        # Unlike in Julia, true and false are not the same as 1 and 0.
        for (x, y) in ((true, 1), (false, 0), (true, 1.0))
            @test T(:p, (x,)) != T(:p, (y,))
            @test !isequal(T(:p, (x,)), T(:p, (y,)))
            @test length(Set([T(:p, (x,)), T(:p, (y,))])) == 2
        end
        @test T(:p, (true,)) == T(:p, (true,))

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

        # A ruleset with a backward rule can't be activated yet, and nothing is changed
        Rules.@inference begin
            inference = Rules.active_inference()
            @test_throws ArgumentError Rules.activate(rules)
            @test isempty(inference.rule_nodes)
            @test isempty(inference.match_index)
        end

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
                       :(f = p(_x)), :(pragma(1)), :bob, :(p(_x > _y)),
                       :(p(_x:(_x < _y))), :(p(__, 1)), :(no(p(_x, __, _))))
            rule = :(Rules.@rule (r, rules) begin
                $clause
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end
        # A constraint can't use a variable of a later clause, or of an existential one
        for clauses in ((:(p(_x > _y)), :(q(_y))), (:(no(p(_z))), :(q(_x > _z))))
            rule = :(Rules.@rule (r, rules) begin
                $(clauses...)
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
            Rules.set_inference_strategy!(:order, :before)
            @test (outer.strategy, outer.when_equal) == (:order, :before)
            # Unknown values are rejected, and the strategy is left unchanged
            @test_throws ArgumentError Rules.set_inference_strategy!(:complexty)
            @test_throws ArgumentError Rules.set_inference_strategy!(:depth, :during)
            @test (outer.strategy, outer.when_equal) == (:order, :before)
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

    @testset "Engine" begin
        facts(inference) = Set(assertion.fact for assertion in values(inference.working_memory))
        F(predicate, arguments...) = Fact(predicate, arguments)
        @test_throws ErrorException Rules.@posit p(1)

        # Forward chaining, with constraints and actions that take several variables
        rules = Rules.Ruleset(:forward)
        Rules.@rule (double, rules) begin
            p(_x)
            =>
            Rules.@posit q(_x, $(2 * _x))
        end
        Rules.@rule (ordered, rules) begin
            q(_x, _y > _x)
            r(_z > _y)
            =>
            Rules.@posit s(_z, _y, _x)
        end
        Rules.@facts (initial, rules) begin
            p(1)
            p(-3)
            r(1)
            r(5)
        end
        result = Rules.@inference begin
            Rules.activate(rules)
            (Rules.start_inference(), facts(Rules.active_inference()))
        end
        @test result == (nothing, Set([F(:p, 1), F(:p, -3), F(:r, 1), F(:r, 5),
                                       F(:q, 1, 2), F(:q, -3, -6), F(:s, 5, 2, 1)]))

        # An existential, and retracting the fact that blocks it
        rules = Rules.Ruleset(:existential)
        Rules.@rule (unblocked, rules) begin
            item(_x)
            no(blocked(_x))
            =>
            Rules.@posit ok(_x)
        end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.activate(rules)
            Rules.@posit item(1)
            Rules.@posit item(2)
            blocker = Rules.@posit blocked(2)
            Rules.start_inference()
            @test F(:ok, 1) in facts(inference)
            @test F(:ok, 2) ∉ facts(inference)
            Rules.retract(blocker)
            Rules.start_inference()
            @test F(:ok, 2) in facts(inference)
            @test inference.cycle == 2
        end

        # Retracting a fact removes the rule instances that it matched, in any clause
        rules = Rules.Ruleset(:retraction)
        Rules.@rule (pair, rules) begin
            a(_x)
            b(_y)
            =>
            Rules.@posit c(_x, _y)
        end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.activate(rules)
            Rules.start_inference()
            agenda() = only(values(inference.agenda))
            a = Rules.@posit a(1)
            b = Rules.@posit b(2)
            @test length(agenda()) == 1
            Rules.retract(b)
            @test isempty(agenda())
            Rules.@posit b(3)
            @test length(agenda()) == 1
            Rules.retract(a)
            @test isempty(agenda())
            Rules.start_inference()
            @test facts(inference) == Set([F(:b, 3)])

            # Retracting a stale assertion of a fact only warns
            Rules.@posit a(1)
            @test_logs (:warn, r"not found") Rules.retract(a)
            @test F(:a, 1) in facts(inference)
        end

        # @replace, and asserting a fact again
        Rules.@inference begin
            a = Rules.@posit p(1)
            b = Rules.@replace a p(2)
            @test facts(Rules.active_inference()) == Set([F(:p, 2)])
            @test b.fact == F(:p, 2)
            @test (@test_logs Rules.@posit(p(2))) === b
        end

        # true and 1 are different facts, and patterns for them have their own match nodes
        fired = Symbol[]
        rules = Rules.Ruleset(:bool)
        Rules.@rule (one, rules) begin
            p(1)
            =>
            push!(fired, :one)
        end
        Rules.@rule (truth, rules) begin
            p(true)
            =>
            push!(fired, :truth)
        end
        Rules.@inference begin
            Rules.activate(rules)
            one = Rules.@posit p(1)
            @test Rules.@posit(p(true)) !== one
            @test facts(Rules.active_inference()) == Set([F(:p, 1), F(:p, true)])
            Rules.start_inference()
            @test sort(fired) == [:one, :truth]
        end

        # Stopping, and errors in actions
        function run_rule(action)
            rules = Rules.Ruleset(:stop)
            Rules.@rule (stop, rules) begin
                go()
                =>
                action()
            end
            Rules.@inference begin
                Rules.activate(rules)
                Rules.@posit go()
                Rules.start_inference()
            end
        end
        @test run_rule(Rules.succeed) === true
        @test run_rule(Rules.fail) === false
        @test run_rule(Rules.stop_simulation) === nothing
        @test_throws ErrorException("boom") run_rule(() -> error("boom"))
        @test isnothing(Rules.current_inference)

        # A shared match node feeds every rule that uses it, rules fire in the order they
        # were defined with the :order strategy, and every node has its own id.
        fired = Symbol[]
        rules = Rules.Ruleset(:order)
        Rules.@rule (second, rules) begin
            q(_y)
            p(_x)
            =>
            push!(fired, :second)
        end
        Rules.@rule (first, rules) begin
            p(_x)
            =>
            push!(fired, :first)
        end
        @test [rule.order for rule in rules.rules] == [1, 2]
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.set_inference_strategy!(:order)
            Rules.activate(rules)
            Rules.@posit p(1)
            Rules.@posit q(1)
            Rules.start_inference()
            @test fired == [:second, :first]
            match_nodes = reduce(vcat, collect(values(inference.match_index)))
            @test length(match_nodes) == 2
            @test sort([node.id for node in match_nodes]) == ["M1", "M2"]
            @test [node.id for node in inference.rule_nodes] == ["R1", "R2"]

            path, io = mktemp()
            close(io)
            Rules.graph_network(path; title="order")
            dot = read(path, String)
            rm(path)
            @test startswith(dot, "digraph G {")
            @test occursin("R2: first", dot)
        end

        # :depth runs the newest rule instance first, and :breadth the oldest, including
        # instances added in the same cycle
        rules = Rules.Ruleset(:recency)
        Rules.@rule (x, rules) begin
            p(_x)
            =>
            push!(fired, (:x, _x))
        end
        Rules.@rule (y, rules) begin
            p(_x)
            q()
            =>
            push!(fired, (:y, _x))
        end
        Rules.@rule (z, rules) begin
            r()
            =>
            Rules.@posit p(1)
            Rules.@posit p(2)
        end
        for (strategy, expected) in ((:depth, [(:y, 2), (:x, 2), (:y, 1), (:x, 1)]),
                                     (:breadth, [(:x, 1), (:y, 1), (:x, 2), (:y, 2)]))
            # Asserted before the inference starts, or by a rule
            for start in ([F(:p, 1), F(:p, 2)], [F(:r)])
                fired = Any[]
                Rules.@inference begin
                    Rules.set_inference_strategy!(strategy)
                    Rules.activate(rules)
                    Rules.@posit q()
                    foreach(Rules.assert, start)
                    Rules.start_inference()
                end
                @test fired == expected
            end
        end

        # Quotes and backslashes in labels are escaped
        rules = Rules.Ruleset(:quotes)
        Rules.@rule (quoted, rules) begin
            _p = p("al", _x:(_x != "a\\b"))
            q(_y:(_y != "\"" * _x))
            no(r(_z != _y * "\""))
            =>
            nothing
        end
        Rules.@inference begin
            Rules.activate(rules)
            path, io = mktemp()
            close(io)
            Rules.graph_network(path; title="\"Quotes\"")
            # GraphViz, if it is installed, can read the file
            if !isnothing(Sys.which("dot"))
                @test success(pipeline(`$(Sys.which("dot")) -Tsvg $path`, stdout=devnull))
            end
            lines = readlines(path)
            rm(path)
            # Every quote is within a label, and a label holds the original text
            label = r"label=\"((?:[^\"\\]|\\.)*)\""
            @test !any(contains('"'), replace.(lines, label => ""))
            unescape(s) = replace(s, r"\\(.)" => m -> m[2] == 'n' ? "\n" : m[2:2])
            labels = [unescape(m[1]) for line in lines for m in eachmatch(label, line)]
            @test length(labels) == 9 # title, R1, J1 to J4, M1 to M3
            clauses = [p.clause for p in only(rules.rules).preconditions]
            @test "\"Quotes\"" in labels
            @test "M1: _p = p(\"al\", _x)\n$(repr(only(clauses[1].match_constraints)))" in
                  labels
            @test "J3: join\n$(repr(only(clauses[2].join_constraints)))" in labels
            @test "J4: join (no)\n$(repr(only(clauses[3].join_constraints)))" in labels
        end

        # A rule that uses the same pattern twice shares one match node between its
        # preconditions, but still adds one rule instance for each match.
        fired = Any[]
        rules = Rules.Ruleset(:same)
        Rules.@rule (same, rules) begin
            p(_x)
            p(_x)
            =>
            push!(fired, _x)
        end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.activate(rules)
            Rules.start_inference()
            Rules.@posit p(1)
            Rules.@posit p(2)
            @test length(only(values(inference.agenda))) == 2
            Rules.start_inference()
            @test sort(fired) == [1, 2]
            @test length(only(values(inference.match_index))) == 1
        end

        # A constraint that throws an error, or returns something other than a Bool, is
        # taken to be false. Then the assertion is undone and a ConstraintError thrown.
        rules = Rules.Ruleset(:errors)
        Rules.@rule (number, rules) begin
            n(_x)
            =>
            nothing
        end
        Rules.@rule (third, rules) begin
            n(_x:(_x % 3 == 0))
            =>
            nothing
        end
        Rules.@rule (unblocked, rules) begin
            n(_x)
            no(blocked(_y > _x))
            =>
            nothing
        end
        Rules.@rule (truthy, rules) begin
            t(_x:(_x + 1))
            =>
            nothing
        end
        thrown(f) = try f(); nothing catch e e end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.activate(rules)
            Rules.start_inference()
            Rules.@posit n(3)
            agenda() = sort(string.(only(values(inference.agenda))))
            before = agenda()
            @test length(before) == 3
            for (fact, exception) in ((:(n(foo)), MethodError),
                                      (:(blocked(foo)), MethodError),
                                      (:(t(1)), TypeError))
                e = thrown(() -> Rules.assert(fact.args[1], fact.args[2:end]...))
                @test e isa Rules.ConstraintError
                @test e.exception isa exception
                @test startswith(sprint(showerror, e),
                                 "ConstraintError: a constraint threw an error while " *
                                 "asserting $fact, so it was not asserted:\n")
                @test facts(inference) == Set([F(:n, 3)])
                @test agenda() == before
                @test isnothing(inference.constraint_error)
            end
            # Matching still works after an error
            Rules.@posit n(6)
            @test length(agenda()) == 6
        end

        # A constraint that throws while a ruleset is matched against working memory
        # leaves it active, with the constraint taken to be false
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.@posit n(foo)
            e = thrown(() -> Rules.activate(rules))
            @test e isa Rules.ConstraintError
            @test e.context == "while activating rule third"
            @test length(inference.rule_nodes) == 4
            Rules.start_inference()
            @test inference.cycle == 2 # number and unblocked
        end

        # A rule activated after facts are asserted counts only the facts with its
        # pattern's predicate for all(...)
        fired = Any[]
        rules = Rules.Ruleset(:all_later)
        Rules.@rule (all_positive, rules) begin
            all(p(_x:(_x > 0)))
            =>
            push!(fired, :all_positive)
        end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.@posit p(1)
            Rules.@posit other(1)
            Rules.activate(rules)
            @test only(inference.match_index[:p]).n[] == 1
            Rules.start_inference()
            @test fired == [:all_positive]
        end

        # Activating a ruleset again only activates the rules added to it since, and
        # asserts its initial facts again
        fired = Any[]
        rules = Rules.Ruleset(:again)
        Rules.@rule (first, rules) begin
            n(_x)
            =>
            push!(fired, (:first, _x))
        end
        Rules.@facts (initial, rules) begin
            n(1)
        end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.activate(rules)
            Rules.activate(rules)
            @test length(inference.rule_nodes) == 1
            Rules.start_inference()
            @test fired == [(:first, 1)]
            Rules.retract(only(values(inference.working_memory)))
            Rules.@rule (second, rules) begin
                n(_x)
                =>
                push!(fired, (:second, _x))
            end
            Rules.activate(rules)
            @test [node.rule.name for node in inference.rule_nodes] == [:first, :second]
            Rules.start_inference()
            @test fired[2:end] == [(:second, 1), (:first, 1)]
        end

        # Undoing a failed assertion puts the agenda back as it was: rule instances keep
        # their places, and a rule that has already run is not added again
        fired = Any[]
        rules = Rules.Ruleset(:undo)
        Rules.@rule (unblocked, rules) begin
            n(_x)
            no(blocked(_))
            =>
            push!(fired, _x)
        end
        Rules.@rule (even, rules) begin
            blocked(_y:(_y % 2 == 0))
            =>
            nothing
        end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.activate(rules)
            Rules.start_inference()
            Rules.@posit n(1)
            Rules.start_inference()
            @test fired == [1]
            Rules.@posit n(2)
            Rules.@posit n(3)
            agenda() = string.(only(values(inference.agenda)))
            before = agenda()
            @test length(before) == 2
            matches = Set(first(inference.rule_nodes).matches)
            seq = inference.next_instance_seq
            # blocked(foo) blocks every instance, then even's constraint throws
            @test_throws Rules.ConstraintError Rules.@posit blocked(foo)
            @test agenda() == before
            @test Set(first(inference.rule_nodes).matches) == matches # in any order
            @test inference.next_instance_seq == seq
            @test isnothing(inference.agenda_log)
            Rules.start_inference()
            @test fired == [1, 3, 2]
        end

        # Rules whose constraints are written the same way, but use different values, do
        # not share a match node
        fired = Any[]
        rules = Rules.Ruleset(:limits)
        for limit in (3, 100)
            Rules.@rule (above, rules) begin
                p(_x > limit)
                =>
                push!(fired, (limit, _x))
            end
        end
        Rules.@inference begin
            Rules.activate(rules)
            Rules.@posit p(5)
            Rules.start_inference()
            @test fired == [(3, 5)]
            @test length(only(values(Rules.active_inference().match_index))) == 2
        end

        # A ruleset sees the facts that were asserted before it was activated, including
        # another ruleset's initial facts, and can be activated after the inference starts.
        function double_rules(name)
            rules = Rules.Ruleset()
            Rules.@rule (double, rules) begin
                p(_x)
                =>
                Rules.@posit q(_x, $name)
            end
            Rules.@rule (start, rules) begin
                =>
                Rules.@posit started($name)
            end
            Rules.@rule (none, rules) begin
                no(blocked())
                =>
                Rules.@posit unblocked($name)
            end
            return rules
        end
        initial = Rules.Ruleset()
        Rules.@facts (initial, initial) begin
            p(1)
        end
        Rules.@inference begin
            inference = Rules.active_inference()
            Rules.@posit p(2)
            Rules.activate(initial)
            Rules.activate(double_rules(:before))
            Rules.start_inference()
            # The second ruleset shares the first one's match and join nodes for p(_x)
            Rules.activate(double_rules(:after))
            Rules.@posit p(3)
            Rules.start_inference()
            @test facts(inference) ==
                  Set([F(:p, 1), F(:p, 2), F(:p, 3),
                       F(:started, :before), F(:started, :after),
                       F(:unblocked, :before), F(:unblocked, :after),
                       (F(:q, i, name) for i in 1:3, name in (:before, :after))...])
        end
    end

    # Load an example into its own module, and return the module. An example runs only
    # when it is run as a script, so loading it prints nothing.
    function load_example(file)
        m = Module()
        output = mktemp() do path, io
            redirect_stdout(io) do
                Base.include(m, joinpath(@__DIR__, "..", "examples", file))
            end
            close(io)
            read(path, String)
        end
        @test isempty(output)
        return m
    end
    # Call the main function of an example module, which was defined after this code
    run_main(m, args...) = Base.invokelatest(getglobal(m, :main), args...)

    @testset "Fizz Buzz example" begin
        # Counting to 100
        fizzbuzz = load_example("Fizzbuzz.jl")
        output = mktemp() do path, io
            redirect_stdout(io) do
                run_main(fizzbuzz)
            end
            close(io)
            read(path, String)
        end
        expected(n) = n % 15 == 0 ? "FIZZBUZZ" : n % 3 == 0 ? "FIZZ" :
                      n % 5 == 0 ? "BUZZ" : string(n)
        lines = split(output, '\n')
        start = findfirst(==("strategy = :complexity"), lines)
        @test !isnothing(start)
        @test lines[start+1:start+100] == expected.(1:100)
        @test all(isempty, lines[start+101:end])
        @test isnothing(Rules.current_inference)
    end

    @testset "Ancestors example" begin
        # Run the example, entering a name on stdin
        example = load_example("Ancestors.jl")
        function run_example(name)
            mktemp() do output_path, output
                mktemp() do input_path, input
                    println(input, name)
                    close(input)
                    open(input_path) do input
                        redirect_stdio(stdin=input, stdout=output) do
                            run_main(example)
                        end
                    end
                end
                close(output)
                read(output_path, String)
            end
        end
        ancestors(output) = filter(contains("ancestor via"), split(output, '\n'))

        output = run_example("penelope")
        @test contains(output, "Find ancestors using depth strategy.")
        # The depth strategy follows the newest request, for the father, first
        @test ancestors(output) == [
            "jessica is an ancestor via penelope",
            "jeremy is an ancestor via penelope",
            "jenny is an ancestor via jeremy",
            "steven is an ancestor via jeremy",
            "loree is an ancestor via steven",
            "john is an ancestor via steven",
            "jason is an ancestor via loree",
            "mary_elizabeth is an ancestor via jessica",
            "homer is an ancestor via jessica",
            "stephanie is an ancestor via homer"]
        @test isempty(ancestors(run_example("nobody")))
        @test isnothing(Rules.current_inference)
    end

    @testset "Towers example" begin
        # Solve the puzzle for 6 rings, in a temporary folder for the graph it writes
        towers = load_example("Towers.jl")
        output = mktempdir() do dir
            cd(dir) do
                mktemp(dir) do path, io
                    redirect_stdout(io) do
                        run_main(towers, 6)
                    end
                    close(io)
                    read(path, String)
                end
            end
        end

        # Replay the moves, checking that each one follows the rules of the puzzle
        pegs = Dict("left" => collect(6:-1:1), "middle" => Int[], "right" => Int[])
        moves = 0
        legal = true
        for move in eachmatch(r"Move ring (\d+) from (\w+) to (\w+)", output)
            ring = parse(Int, move[1])
            from, to = pegs[move[2]], pegs[move[3]]
            legal &= !isempty(from) && last(from) == ring &&
                     (isempty(to) || last(to) > ring)
            legal || break
            push!(to, pop!(from))
            moves += 1
        end
        @test legal
        @test moves == 2^6 - 1
        @test pegs["right"] == 6:-1:1
        @test contains(output, "Problem solved")
    end

    # An inference updated by random assertions and retractions must have the same rule
    # matches as one built from scratch with the same final facts. This checks matching,
    # joins, existentials, retraction, activating rules late, and undoing failed assertions
    # together. No rule is run: start_inference(iterations=0) only starts the inference.
    @testset "Consistency" begin
        function consistency_rules()
            rules = Rules.Ruleset(:consistency)
            Rules.@rule (join2, rules) begin
                p(_x)
                q(_x, _y)
                =>
                nothing
            end
            Rules.@rule (join_constraint, rules) begin
                p(_x)
                q(_z, _y > _x)
                =>
                nothing
            end
            Rules.@rule (not_blocked, rules) begin
                p(_x)
                no(b(_x))
                =>
                nothing
            end
            Rules.@rule (all_bigger, rules) begin
                p(_x)
                all(q(_, _y:(_y > _x)))
                =>
                nothing
            end
            Rules.@rule (none_first, rules) begin
                no(b(_))
                q(_x, _)
                =>
                nothing
            end
            Rules.@rule (all_first, rules) begin
                all(p(_x:(_x > 0)))
                =>
                nothing
            end
            Rules.@rule (same_twice, rules) begin
                p(_x)
                p(_y > _x)
                =>
                nothing
            end
            # Throws a ConstraintError for q(bad, ...)
            Rules.@rule (throws, rules) begin
                q(_x:(_x % 2 == 0), _)
                =>
                nothing
            end
            Rules.@rule (bound, rules) begin
                _f = p(_x)
                no(q(_x, _x))
                =>
                nothing
            end
            Rules.@rule (empty, rules) begin
                =>
                nothing
            end
            return rules
        end

        # The matches of each rule node, as facts and values rather than assertions
        function rule_matches(inference)
            value(v) = v isa Assertion ? v.fact : v
            Dict(node.rule.name =>
                 Set((Set(a.fact for a in m.assertions),
                      Set(k => value(v) for (k, v) in m.bindings))
                     for m in node.matches)
                 for node in inference.rule_nodes)
        end

        function random_fact(rng)
            value() = rand(rng, -1:3)
            k = rand(rng, 1:10)
            k <= 4 ? Fact(:p, (value(),)) :
            k <= 8 ? Fact(:q, (rand(rng) < 0.1 ? :bad : value(), value())) :
                     Fact(:b, (value(),))
        end

        # Return whether the inference is consistent, and the number of constraint errors
        function trial(seed; steps=60)
            rng = Random.Xoshiro(seed)
            rules = consistency_rules()
            errors = 0
            catch_constraint_error(f) =
                try
                    f()
                catch e
                    e isa ConstraintError || rethrow()
                    errors += 1
                end
            # Activate the rules and start the inference at random points
            activate_at, start_at = rand(rng, 0:steps), rand(rng, 0:steps)
            inference = Rules.Inference()
            Rules.@inference inference begin
                for step in 0:steps
                    step == activate_at && catch_constraint_error(() -> Rules.activate(rules))
                    step == start_at && Rules.start_inference(iterations=0)
                    if rand(rng) < 0.65 || isempty(inference.working_memory)
                        catch_constraint_error(() -> Rules.assert(random_fact(rng)))
                    else
                        Rules.retract(rand(rng, collect(values(inference.working_memory))))
                    end
                end
                activate_at > steps && catch_constraint_error(() -> Rules.activate(rules))
                Rules.start_inference(iterations=0)
            end
            # Build an inference from scratch: the facts, then the rules
            fresh = Rules.Inference()
            Rules.@inference fresh begin
                foreach(Rules.assert, [a.fact for a in values(inference.working_memory)])
                catch_constraint_error(() -> Rules.activate(rules))
                Rules.start_inference(iterations=0)
            end
            # The agenda holds an instance for each match of each rule node
            agenda_consistent = all(inference.rule_nodes) do node
                instances = (i for queue in values(inference.agenda) for i in queue)
                Set(i.match for i in instances if i.rule_node === node) == Set(node.matches)
            end
            return rule_matches(inference) == rule_matches(fresh) && agenda_consistent,
                   errors
        end

        results = [trial(seed) for seed in 1:500]
        @test isempty([seed for (seed, (consistent, _)) in enumerate(results)
                       if !consistent])
        @test sum(last, results) > 0 # failed assertions were undone
    end
end
