#   ____        _      _____             _               _ _   |  Julia Rules Engine
#  |  _ \ _   _| | ___| ____|_ __   __ _(_)_ __   ___   (_) |  |  
#  | |_) | | | | |/ _ \  _| | '_ \ / _` | | '_ \ / _ \  | | |  |  M. Douglas Williams
#  |  _ <| |_| | |  __/ |___| | | | (_| | | | | |  __/_ | | |  |  and other contributors
#  |_| \_\\__,_|_|\___|_____|_| |_|\__, |_|_| |_|\___(_)/ |_|  |  
#                                  |___/              |__/     |  
#
# A Hybrid Forward and Backward Chaining Rule-Based Inference Engine and Language in Julia
#
# Licensed under the MIT License. See LICENSE.md file in the project root for full license
# information.

using RuleEngine
using Random
using Test

@testset "RuleEngine.jl" begin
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
        @test ispattern(Pattern(:parent, (:bob, nothing)))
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

    @testset "$T display" for T in (Fact, Pattern, RuleEngine.Pragma)
        @test string(T(:p, ())) == "p()"
        @test string(T(:p, (:al, "al", 1, 2.5, true))) == "p(al, \"al\", 1, 2.5, true)"
    end

    @testset "$T with fields" for T in (Fact, Pattern)
        # Fields are sorted by name, so their order does not matter.
        x = T(:person, (name=:bob, age=42))
        @test x.arguments === (age=42, name=:bob)
        @test x == T(:person, (age=42, name=:bob))
        @test isequal(x, T(:person, (age=42, name=:bob)))
        @test hash(x) == hash(T(:person, (age=42, name=:bob)))
        @test length(Set([x, T(:person, (age=42, name=:bob))])) == 1
        @test string(x) == "person(age=42, name=bob)"
        @test string(T(:p, (b="al", a=:al))) == "p(a=al, b=\"al\")"

        # A fact with no fields is the same as one with no arguments.
        @test T(:p, NamedTuple()).arguments === ()
        @test T(:p, NamedTuple()) == T(:p, ())

        # Fields must have the same names and values.
        @test x != T(:person, (name=:bob, age=43))
        @test x != T(:person, (name=:bob, years=42))
        @test x != T(:person, (name=:bob,))
        @test x != T(:person, (name=:bob, age=42, city="Leeds"))
        @test T(:p, (a=true,)) != T(:p, (a=1,))
        @test !isequal(T(:p, (a=0.0,)), T(:p, (a=-0.0,)))
        @test isequal(T(:p, (a=NaN,)), T(:p, (a=NaN,)))

        # Fields are never the same as positional arguments.
        @test T(:person, (age=42, name=:bob)) != T(:person, (42, :bob))
        @test !isequal(T(:person, (age=42, name=:bob)), T(:person, (42, :bob)))
        @test length(Set([T(:person, (age=42, name=:bob)), T(:person, (42, :bob))])) == 2
    end

    @testset "Well-formed fields" begin
        @test isfact(Fact(:person, (name=:bob, age=42, city="Leeds", alive=true,
                                    spouse=nothing)))
        for s in (:_, :__, :_x)
            @test !isfact(Fact(:person, NamedTuple{(s,)}((:bob,))))
            @test !isfact(Fact(:person, (name=s,)))
            @test !ispattern(Pattern(:person, NamedTuple{(s,)}((:bob,))))
        end
        @test !isfact(Fact(:person, (name=[1],)))
        @test ispattern(Pattern(:person, (name=:_n, age=:_, city="Leeds", spouse=nothing)))
        # __ is not a field value: a pattern with fields already allows more fields.
        @test !ispattern(Pattern(:person, (name=:__,)))
        @test !ispattern(Pattern(:person, (name=[1],)))
        # Assertions check their facts.
        @test RuleEngine.Assertion(1, Fact(:person, (name=:bob,))).fact ==
              Fact(:person, (name=:bob,))
        @test_throws ArgumentError RuleEngine.Assertion(1, Fact(:person, (name=:_x,)))
    end

    @testset "Accessors for $(nameof(f))" for f in (identity, x -> Assertion(1, x))
        bob = f(Fact(:person, (name=:bob, age=42, spouse=nothing)))
        @test bob[:name] === :bob
        @test bob[:age] === 42
        @test bob[:spouse] === nothing
        @test_throws KeyError(:city) bob[:city]
        @test_throws ArgumentError bob[1]
        @test haskey(bob, :spouse)
        @test !haskey(bob, :city)
        @test get(bob, :age, 0) === 42
        @test get(bob, :spouse, 0) === nothing
        @test get(bob, :city, "unknown") == "unknown"

        parent = f(Fact(:parent, (:bob, "al", true)))
        @test parent[1] === :bob
        @test parent[2] == "al"
        @test parent[3] === true
        @test_throws BoundsError parent[4]
        @test_throws BoundsError parent[0]
        # A fact with positional arguments has no fields.
        @test_throws KeyError parent[:bob]
        @test !haskey(parent, :bob)
        @test get(parent, :bob, 0) === 0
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
        x = RuleEngine.extend(RuleEngine.null_bindings, :_x, 1)
        xy = RuleEngine.extend(x, :_y, :al)
        @test isempty(RuleEngine.null_bindings)
        @test !haskey(x, :_y)
        @test xy[:_x] == 1
        @test xy[:_y] == :al
        @test Set(keys(xy)) == Set([:_x, :_y])
        @test xy == RuleEngine.extend(RuleEngine.extend(RuleEngine.Bindings(), :_y, :al), :_x, 1)
        @test_throws KeyError x[:_y]
        @test_throws ArgumentError RuleEngine.extend(x, :_x, 2)
        for s in (:bob, :_, :__)
            @test_throws ArgumentError RuleEngine.extend(x, s, 2)
        end
    end

    @testset "Matches" begin
        a = [Assertion(i, Fact(:p, (i,))) for i in 1:3]
        match(assertions) = RuleEngine.Match(assertions, RuleEngine.null_bindings)
        # A joined match's left key is the key of the left match it was joined from: its
        # assertions without the first
        @test RuleEngine.match_key(match(a)) == [1, 2, 3]
        @test RuleEngine.left_key(match(a)) == RuleEngine.match_key(match(a[2:3])) == [2, 3]
        @test RuleEngine.left_key(match(a[1:1])) == RuleEngine.match_key(match(a[1:0])) == []

        bindings = RuleEngine.extend(RuleEngine.null_bindings, :_x, 1)
        @test string(RuleEngine.Match(a[1:2], bindings)) == "([f-1, f-2], {_x=>1(Int64)})"
        @test string(RuleEngine.null_match) == "([], {})"

        # Equal matches are one set entry, whatever order their variables were bound in.
        xy = RuleEngine.extend(bindings, :_y, NaN)
        yx = RuleEngine.extend(RuleEngine.extend(RuleEngine.null_bindings, :_y, NaN), :_x, 1)
        @test match(a) == match(copy(a))
        @test isequal(RuleEngine.Match(a, xy), RuleEngine.Match(a, yx))
        @test length(Set([RuleEngine.Match(a, xy), RuleEngine.Match(a, yx)])) == 1
        @test match(a) != match(a[1:2])
        @test match(a) != match(reverse(a))
        @test match(a) != RuleEngine.Match(a, bindings)

        # A match does not change with the vector it was made from.
        assertions = a[1:2]
        m = match(assertions)
        push!(assertions, a[3])
        @test m == match(a[1:2])
    end

    @testset "Counts" begin
        match(i) = RuleEngine.Match([Assertion(i, Fact(:p, (i,)))], RuleEngine.null_bindings)
        counts = RuleEngine.Counts()
        @test counts[match(1)] == 0
        @test RuleEngine.increment!(counts, match(1)) == 1
        @test RuleEngine.increment!(counts, match(1)) == 2
        @test counts[match(1)] == 2
        @test counts[match(2)] == 0
        @test RuleEngine.decrement!(counts, match(1)) == 1
        @test RuleEngine.decrement!(counts, match(1)) == 0
        @test isempty(counts.table)

        # A failed decrement leaves the count unchanged.
        @test_throws ErrorException RuleEngine.decrement!(counts, match(1))
        @test counts[match(1)] == 0

        RuleEngine.increment!(counts, match(1))
        @test delete!(counts, match(1)) === counts
        @test counts[match(1)] == 0
    end

    @testset "Unify" begin
        unify(p, f, bindings...) = RuleEngine.unify(Pattern(:p, p), Fact(:p, f), bindings...)
        x = RuleEngine.extend(RuleEngine.null_bindings, :_x, :bob)

        # Constants and wildcards match without binding anything.
        for (p, f) in (((), ()), ((:bob, "al", 1), (:bob, "al", 1)), ((1,), (1.0,)),
                       ((NaN,), (NaN,)), ((:_, :_), (:bob, :al)),
                       ((:bob, :__), (:bob, :al, 1)))
            @test unify(p, f) == RuleEngine.null_bindings
        end
        for (p, f) in (((:bob,), (:al,)), ((:bob,), ("bob",)), ((true,), (1,)),
                       ((0.0,), (-0.0,)), ((), (:bob,)), ((:bob,), (:bob, :al)),
                       ((:bob, :al), (:bob,)), ((:bob, :__), (:bob,)))
            @test unify(p, f) === nothing
        end
        @test RuleEngine.unify(Pattern(:p, (:bob,)), Fact(:q, (:bob,))) === nothing
        # A positional pattern does not match a fact with fields, even by position.
        @test RuleEngine.unify(Pattern(:p, (:_x, :_y)), Fact(:p, (a=1, b=2))) === nothing
        @test RuleEngine.unify(Pattern(:p, (:__,)), Fact(:p, (a=1,))) === nothing

        # Variables are bound once, and must then match their value.
        @test unify((:_x, :al), (:bob, :al)) == x
        @test unify((:_x, :_x), (:bob, :bob)) == x
        @test unify((:_x, :_x), (:bob, :al)) === nothing
        @test unify((:_x, :_x), (1, true)) === nothing
        @test unify((:_x, :_x), (1, 1.0)) !== nothing
        @test unify((:_x, :_y), (:bob, :al), x) == RuleEngine.extend(x, :_y, :al)
        @test unify((:_x,), (:al,), x) === nothing
        @test length(x) == 1

        @test_throws ArgumentError unify((:__, :al), (:bob, :al))
    end

    @testset "Unify fields" begin
        unify(p, f, bindings...) = RuleEngine.unify(Pattern(:p, p), Fact(:p, f), bindings...)
        bind(pairs...) = foldl((b, (v, x)) -> RuleEngine.extend(b, v, x), pairs;
                               init=RuleEngine.null_bindings)
        bob = (name=:bob, age=42, city="Leeds", spouse=nothing)

        # Fields match by name, in any order, and the fact may have more fields.
        @test unify((name=:bob,), bob) == RuleEngine.null_bindings
        @test unify((city="Leeds", name=:bob), bob) == RuleEngine.null_bindings
        @test unify((age=42.0, spouse=nothing), bob) == RuleEngine.null_bindings
        @test unify((name=:_, age=:_), bob) == RuleEngine.null_bindings
        @test unify((age=:_a, name=:_n), bob) == bind(:_n => :bob, :_a => 42)
        @test unify((name=:_n, city=:_c), bob)[:_c] == "Leeds"

        # Every field the pattern names must be in the fact, with a matching value.
        @test unify((name=:al,), bob) === nothing
        @test unify((name="bob",), bob) === nothing
        @test unify((name=:bob, job=:_), bob) === nothing
        @test unify((name=:bob, job=nothing), bob) === nothing
        @test unify((spouse=:_s, name=:al), bob) === nothing
        @test unify((alive=true,), (alive=1,)) === nothing
        @test unify((alive=1,), (alive=true,)) === nothing
        @test RuleEngine.unify(Pattern(:p, (name=:bob,)), Fact(:q, bob)) === nothing

        # Variables are bound once, and must then match their value, across fields too.
        @test unify((a=:_x, b=:_x), (a=1, b=1.0)) == bind(:_x => 1)
        @test unify((a=:_x, b=:_x), (a=1, b=2)) === nothing
        @test unify((a=:_x, b=:_x), (a=1, b=true)) === nothing
        @test unify((name=:_n,), bob, bind(:_n => :bob)) == bind(:_n => :bob)
        @test unify((name=:_n,), bob, bind(:_n => :al)) === nothing
        @test unify((age=:_a,), bob, bind(:_n => :bob)) == bind(:_n => :bob, :_a => 42)

        # Fields never match positional arguments, either way round.
        @test unify((a=:_x,), (1,)) === nothing
        @test unify((:_x,), (a=1,)) === nothing
        @test unify((:_x, :_y), (a=1, b=2)) === nothing
        @test unify((:__,), (a=1,)) === nothing

        # The kinds can be worked out once and reused, as match nodes do.
        pattern = Pattern(:p, (name=:_n, age=:_))
        kinds = RuleEngine.argument_kinds(pattern)
        @test RuleEngine.unify(pattern, Fact(:p, bob), RuleEngine.null_bindings, kinds) ==
              bind(:_n => :bob)

        @test_throws ArgumentError unify((name=:__,), bob)
    end

    @testset "Rule DSL" begin
        rules = RuleEngine.Ruleset(:test)
        small(x) = x < 10
        # Constraint functions take bindings, such as bind(:_x => 1)
        bind(pairs...) = foldl((b, (v, x)) -> RuleEngine.extend(b, v, x), pairs;
                               init=RuleEngine.null_bindings)

        # Constraints and actions can use local functions and variables.
        limit = 3
        RuleEngine.@rule (local_scope, rules, priority = 5 + 5) begin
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
        @test [f(bind(:_x => 1, :_y => 4)) for f in precondition.match_functions] ==
              [true, true]
        @test [f(bind(:_x => 10, :_y => 3)) for f in precondition.match_functions] ==
              [false, false]
        @test RuleEngine.apply(rule, [1, 4]) == 8

        # Each form of constraint binds the variable and is checked.
        RuleEngine.@rule (forms, rules) begin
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
            @test f(bind(:_x => 4))
            @test !f(bind(:_x => 3))
        end
        @test [RuleEngine.count_operators(only(p.clause.match_constraints))
               for p in rules.rules[end].preconditions] == [1, 1, 3, 2, 1, 2, 1]

        # Existential variables are not visible to later clauses or the action.
        RuleEngine.@rule (existential, rules) begin
            no(p(_x, _z))
            q(_x)
            =>
            _x
        end
        @test rules.rules[end].preconditions[1].existential === :no
        @test rules.rules[end].preconditions[2].clause.join_variables == [:_x]
        @test RuleEngine.apply(rules.rules[end], [1]) == 1

        # A join function takes the joined bindings, and only looks up the variables its
        # constraint uses. The join variables still include the assertion variable.
        RuleEngine.@rule (joins, rules) begin
            _f = p(_x)
            q(_y > _x)
            r(_z)
            =>
            (_f, _x, _y, _z)
        end
        precondition = rules.rules[end].preconditions[2]
        @test precondition.clause.join_variables == [:_f, :_x, :_y]
        @test isempty(precondition.match_functions)
        @test only(precondition.join_functions)(bind(:_x => 1, :_y => 2))
        @test !only(precondition.join_functions)(bind(:_x => 2, :_y => 2))
        @test RuleEngine.apply(rules.rules[end], [1, 2, 3, 4]) == (1, 2, 3, 4)

        RuleEngine.@rule (backward, rules) begin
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
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            @test_throws ArgumentError RuleEngine.activate(rules)
            @test isempty(inference.rule_nodes)
            @test isempty(inference.match_index)
        end

        RuleEngine.@facts (initial, rules) begin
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
            rule = :(RuleEngine.@rule (r, rules) begin
                $clause
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end
        # A constraint can't use a variable of a later clause, or of an existential one
        for clauses in ((:(p(_x > _y)), :(q(_y))), (:(no(p(_z))), :(q(_x > _z))))
            rule = :(RuleEngine.@rule (r, rules) begin
                $(clauses...)
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end

        for clause in (:(p(_x)), :(p(1 + 1)), :(p(:bob)), :bob)
            facts = :(RuleEngine.@facts (f, rules) begin
                $clause
            end)
            @test expansion_error(facts) isa ArgumentError
        end
    end

    @testset "Rule DSL fields" begin
        rules = RuleEngine.Ruleset(:fields)
        bind(pairs...) = foldl((b, (v, x)) -> RuleEngine.extend(b, v, x), pairs;
                               init=RuleEngine.null_bindings)

        # Fields can have constants, wildcards, nothing, variables, and constraints, and
        # can follow a semicolon. They are sorted by name.
        RuleEngine.@rule (fields, rules) begin
            _p = person(name=_n, age=_a:(_a >= 18), city=_, spouse=nothing, job="cook")
            person(; name=_m, age=_b > _a)
            =>
            (_p, _n, _a, _m, _b)
        end
        rule = rules.rules[end]
        first, second = rule.preconditions
        @test first.match_pattern == Pattern(:person, (name=:_n, age=:_a, city=:_,
                                                       spouse=nothing, job="cook"))
        @test keys(first.match_pattern.arguments) == (:age, :city, :job, :name, :spouse)
        @test first.clause.match_variables == [:_p, :_a, :_n]
        @test only(first.clause.match_constraints) == :(_a >= 18)
        @test second.match_pattern == Pattern(:person, (name=:_m, age=:_b))
        @test only(second.clause.join_constraints) == :(_b > _a)
        # The action takes the variables in the order of the sorted fields.
        @test second.clause.action_variables == [:_p, :_a, :_n, :_b, :_m]
        @test rule.action(:p, 42, :bob, 50, :al) == (:p, :bob, 42, :al, 50)
        @test only(first.match_functions)(bind(:_a => 18))
        @test !only(first.match_functions)(bind(:_a => 17))

        # Existential patterns can have fields too.
        RuleEngine.@rule (no_city, rules) begin
            person(name=_n)
            no(person(name=_n, city=_c:(_c != "Leeds")))
            =>
            _n
        end
        @test rules.rules[end].preconditions[2].existential === :no
        @test rules.rules[end].preconditions[2].match_pattern ==
              Pattern(:person, (name=:_n, city=:_c))

        RuleEngine.@facts (initial, rules) begin
            person(name=bob, age=42, city="Leeds", spouse=_, alive=true)
            person(; age=-2.5, name=nothing)
            done()
        end
        @test rules.facts == [Fact(:person, (name=:bob, age=42, city="Leeds",
                                             spouse=nothing, alive=true)),
                              Fact(:person, (name=nothing, age=-2.5)),
                              Fact(:done, ())]

        # Mixing positional arguments and fields, giving a field twice, a wildcard or
        # variable as a field name, and __ as a field value are errors.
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
        for clause in (:(p(bob, age=1)), :(p(bob; age=1)), :(p(age=1, age=2)),
                       :(p(_x=1)), :(p(_=1)), :(p(__=1)), :(p(age=__)),
                       :(p(name=_n, age=__)), :(p(; age)), :(p(age=_a:true)),
                       :(p(age=1 + 1)), :(p(age=:bob)), :(no(p(age=_a), q(_a))))
            rule = :(RuleEngine.@rule (r, rules) begin
                $clause
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end
        for clause in (:(p(bob, age=1)), :(p(age=1, age=2)), :(p(_x=1)), :(p(age=_x)),
                       :(p(age=1 + 1)), :(p(age=:bob)))
            facts = :(RuleEngine.@facts (f, rules) begin
                $clause
            end)
            @test expansion_error(facts) isa ArgumentError
        end
        for clause in (:(p(bob, age=1)), :(p(age=1, age=2)))
            @test expansion_error(:(RuleEngine.@posit $clause)) isa ArgumentError
        end
    end

    @testset "Network" begin
        rules = RuleEngine.Ruleset(:network)
        RuleEngine.@rule (r, rules) begin
            p(_x > 1)
            =>
            _x
        end
        rule = only(rules.rules)
        precondition = only(rule.preconditions)
        match(i) = RuleEngine.Match([Assertion(i, Fact(:p, (i,)))],
                                    RuleEngine.extend(RuleEngine.null_bindings, :_x, i))
        matches() = RuleEngine.OrderedSet{RuleEngine.Match}()
        nodes() = RuleEngine.AbstractNode[]
        weights() = Dict{RuleEngine.AbstractNode, Int64}()

        match_node = RuleEngine.MatchNode("m1", nodes(), matches(), precondition,
                                          precondition.match_functions, Ref(0))
        join_node = RuleEngine.BindingJoinNode("j1", nodes(), matches(), nothing, match_node,
                                               Function[], weights())
        existential_node = RuleEngine.ExistentialJoinNode("e1", nodes(), matches(), join_node,
                                                          match_node, Function[], weights(),
                                                          :no, RuleEngine.Counts())
        rule_node = RuleEngine.RuleNode("r1", join_node, rule)

        RuleEngine.link_nodes(match_node, join_node)
        RuleEngine.link_nodes(join_node, rule_node)
        @test only(match_node.successors) === join_node
        @test only(join_node.successors) === rule_node

        # Matches are kept once each, in the order they were added, and are removed by value.
        for i in (3, 1, 3, 2)
            RuleEngine.add_match(match(i), match_node)
        end
        @test collect(match_node.matches) == [match(3), match(1), match(2)]
        RuleEngine.remove_match(match(1), match_node)
        RuleEngine.remove_match(match(4), match_node)
        @test collect(match_node.matches) == [match(3), match(2)]

        match_node.n[] += 1
        @test sprint(RuleEngine.print_node, match_node) ==
              "Match node: m1\n  n = 1\n  Matches:\n" *
              "    1: ([f-3], {_x=>3(Int64)})\n    2: ([f-2], {_x=>2(Int64)})\n"
        @test sprint(RuleEngine.print_node, join_node) == "Binding join node: j1\n"
        RuleEngine.add_match(match(2), existential_node)
        RuleEngine.increment!(existential_node.counts, match(2))
        @test sprint(RuleEngine.print_node, existential_node) ==
              "Existential join node: e1\n  Matches:\n    1: ([f-2], {_x=>2(Int64)})\n" *
              "  Counts:\n    ([f-2], {_x=>2(Int64)}): 1\n"
        @test sprint(RuleEngine.print_node, rule_node) == "Rule node: r1\n"

        instance = RuleEngine.RuleInstance(rule_node, rule.priority, 7, rule, match(2), (7, 1))
        @test string(instance) == "r(0:7): ([f-2], {_x=>2(Int64)})"
    end

    @testset "Inference" begin
        @test isnothing(RuleEngine.current_inference)
        @test_throws ErrorException RuleEngine.inference_next_seq!()

        # @inference makes a new current inference, returns the body's value, and restores
        # the previous inference even when the body throws an error.
        outer = RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            @test RuleEngine.inference_next_seq!() == 1
            @test RuleEngine.inference_next_seq!() == 2
            RuleEngine.@inference begin
                @test RuleEngine.active_inference() !== inference
                @test RuleEngine.inference_next_seq!() == 1
            end
            @test_throws DomainError RuleEngine.@inference throw(DomainError(0))
            @test RuleEngine.active_inference() === inference
            inference
        end
        @test outer isa RuleEngine.Inference
        @test outer.next_seq == 3
        @test isnothing(RuleEngine.current_inference)

        # @inference can also use a given inference.
        @test RuleEngine.@inference(outer, RuleEngine.inference_next_seq!()) == 3
        RuleEngine.@inference outer begin
            RuleEngine.set_inference_strategy!(:breadth)
            @test (outer.strategy, outer.when_equal) == (:breadth, :after)
            RuleEngine.set_inference_strategy!(:order, :before)
            @test (outer.strategy, outer.when_equal) == (:order, :before)
            # Unknown values are rejected, and the strategy is left unchanged
            @test_throws ArgumentError RuleEngine.set_inference_strategy!(:complexty)
            @test_throws ArgumentError RuleEngine.set_inference_strategy!(:depth, :during)
            @test (outer.strategy, outer.when_equal) == (:order, :before)
        end
        @test isnothing(RuleEngine.current_inference)

        # Trace output is only evaluated and printed when the trace flag is set.
        function trace_output(trace)
            mktemp() do path, io
                redirect_stdout(io) do
                    RuleEngine.@inference begin
                        RuleEngine.active_inference().trace = trace
                        RuleEngine.@inference_trace "cycle $(1 + 1)"
                    end
                end
                close(io)
                read(path, String)
            end
        end
        @test trace_output(true) == "cycle 2\n"
        @test trace_output(false) == ""

        # Printing
        inference = RuleEngine.Inference()
        for i in 1:2
            inference.working_memory[i] = Assertion(i, Fact(:p, (i,)))
        end
        rules = RuleEngine.Ruleset(:printing)
        RuleEngine.@rule (r, rules) begin
            p(_x)
            =>
            _x
        end
        rule = only(rules.rules)
        precondition = only(rule.preconditions)
        match = RuleEngine.Match([inference.working_memory[1]],
                                 RuleEngine.extend(RuleEngine.null_bindings, :_x, 1))
        match_node = RuleEngine.MatchNode("M1", RuleEngine.AbstractNode[],
                                          RuleEngine.OrderedSet([match]), precondition,
                                          precondition.match_functions, Ref(1))
        join_node = RuleEngine.BindingJoinNode("J2", RuleEngine.AbstractNode[],
                                               RuleEngine.OrderedSet{RuleEngine.Match}(),
                                               inference.initial_join, match_node, Function[],
                                               Dict{RuleEngine.AbstractNode, Int64}())
        rule_node = RuleEngine.RuleNode("R1", join_node, rule)
        push!(rule_node.matches, match)
        push!(inference.rule_nodes, rule_node)
        queue = RuleEngine.AgendaQueue()
        push!(queue, RuleEngine.RuleInstance(rule_node, 0, 1, rule, match, (1, 1)))
        inference.agenda[0] = queue
        @test sprint(RuleEngine.inference, inference) == """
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
        @test sprint(RuleEngine.wm, inference) ==
              "Working Memory: 2 entries\n  f-1: p(1)\n  f-2: p(2)\n"
    end

    @testset "Engine" begin
        facts(inference) = Set(assertion.fact for assertion in values(inference.working_memory))
        F(predicate, arguments...) = Fact(predicate, arguments)
        @test_throws ErrorException RuleEngine.@posit p(1)

        # Forward chaining, with constraints and actions that take several variables
        rules = RuleEngine.Ruleset(:forward)
        RuleEngine.@rule (double, rules) begin
            p(_x)
            =>
            RuleEngine.@posit q(_x, $(2 * _x))
        end
        RuleEngine.@rule (ordered, rules) begin
            q(_x, _y > _x)
            r(_z > _y)
            =>
            RuleEngine.@posit s(_z, _y, _x)
        end
        RuleEngine.@facts (initial, rules) begin
            p(1)
            p(-3)
            r(1)
            r(5)
        end
        result = RuleEngine.@inference begin
            RuleEngine.activate(rules)
            (RuleEngine.start_inference(), facts(RuleEngine.active_inference()))
        end
        @test result == (nothing, Set([F(:p, 1), F(:p, -3), F(:r, 1), F(:r, 5),
                                       F(:q, 1, 2), F(:q, -3, -6), F(:s, 5, 2, 1)]))

        # An existential, and retracting the fact that blocks it
        rules = RuleEngine.Ruleset(:existential)
        RuleEngine.@rule (unblocked, rules) begin
            item(_x)
            no(blocked(_x))
            =>
            RuleEngine.@posit ok(_x)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.@posit item(1)
            RuleEngine.@posit item(2)
            blocker = RuleEngine.@posit blocked(2)
            RuleEngine.start_inference()
            @test F(:ok, 1) in facts(inference)
            @test F(:ok, 2) ∉ facts(inference)
            RuleEngine.retract(blocker)
            RuleEngine.start_inference()
            @test F(:ok, 2) in facts(inference)
            @test inference.cycle == 2
        end

        # Retracting a fact removes the rule instances that it matched, in any clause
        rules = RuleEngine.Ruleset(:retraction)
        RuleEngine.@rule (pair, rules) begin
            a(_x)
            b(_y)
            =>
            RuleEngine.@posit c(_x, _y)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.start_inference()
            agenda() = only(values(inference.agenda))
            a = RuleEngine.@posit a(1)
            b = RuleEngine.@posit b(2)
            @test length(agenda()) == 1
            RuleEngine.retract(b)
            @test isempty(agenda())
            RuleEngine.@posit b(3)
            @test length(agenda()) == 1
            RuleEngine.retract(a)
            @test isempty(agenda())
            RuleEngine.start_inference()
            @test facts(inference) == Set([F(:b, 3)])

            # Retracting a stale assertion of a fact only warns
            RuleEngine.@posit a(1)
            @test_logs (:warn, r"not found") RuleEngine.retract(a)
            @test F(:a, 1) in facts(inference)
        end

        # @replace, and asserting a fact again
        RuleEngine.@inference begin
            a = RuleEngine.@posit p(1)
            b = RuleEngine.@replace a p(2)
            @test facts(RuleEngine.active_inference()) == Set([F(:p, 2)])
            @test b.fact == F(:p, 2)
            @test (@test_logs RuleEngine.@posit(p(2))) === b
        end

        # true and 1 are different facts, and patterns for them have their own match nodes
        fired = Symbol[]
        rules = RuleEngine.Ruleset(:bool)
        RuleEngine.@rule (one, rules) begin
            p(1)
            =>
            push!(fired, :one)
        end
        RuleEngine.@rule (truth, rules) begin
            p(true)
            =>
            push!(fired, :truth)
        end
        RuleEngine.@inference begin
            RuleEngine.activate(rules)
            one = RuleEngine.@posit p(1)
            @test RuleEngine.@posit(p(true)) !== one
            @test facts(RuleEngine.active_inference()) == Set([F(:p, 1), F(:p, true)])
            RuleEngine.start_inference()
            @test sort(fired) == [:one, :truth]
        end

        # Stopping, and errors in actions
        function run_rule(action)
            rules = RuleEngine.Ruleset(:stop)
            RuleEngine.@rule (stop, rules) begin
                go()
                =>
                action()
            end
            RuleEngine.@inference begin
                RuleEngine.activate(rules)
                RuleEngine.@posit go()
                RuleEngine.start_inference()
            end
        end
        @test run_rule(RuleEngine.succeed) === true
        @test run_rule(RuleEngine.fail) === false
        @test run_rule(RuleEngine.stop_simulation) === nothing
        @test_throws ErrorException("boom") run_rule(() -> error("boom"))
        @test isnothing(RuleEngine.current_inference)

        # A shared match node feeds every rule that uses it, rules fire in the order they
        # were defined with the :order strategy, and every node has its own id.
        fired = Symbol[]
        rules = RuleEngine.Ruleset(:order)
        RuleEngine.@rule (second, rules) begin
            q(_y)
            p(_x)
            =>
            push!(fired, :second)
        end
        RuleEngine.@rule (first, rules) begin
            p(_x)
            =>
            push!(fired, :first)
        end
        @test [rule.order for rule in rules.rules] == [1, 2]
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.set_inference_strategy!(:order)
            RuleEngine.activate(rules)
            RuleEngine.@posit p(1)
            RuleEngine.@posit q(1)
            RuleEngine.start_inference()
            @test fired == [:second, :first]
            match_nodes = reduce(vcat, collect(values(inference.match_index)))
            @test length(match_nodes) == 2
            @test sort([node.id for node in match_nodes]) == ["M1", "M2"]
            @test [node.id for node in inference.rule_nodes] == ["R1", "R2"]

            path, io = mktemp()
            close(io)
            RuleEngine.graph_network(path; title="order")
            dot = read(path, String)
            rm(path)
            @test startswith(dot, "digraph G {")
            @test occursin("R2: first", dot)
        end

        # Defining a rule again replaces it and keeps its position in the ruleset
        RuleEngine.@rule (second, rules) begin
            p(_x)
            =>
            push!(fired, :second_redefined)
        end
        @test [rule.name for rule in rules.rules] == [:second, :first]
        @test [rule.order for rule in rules.rules] == [1, 2]
        empty!(fired)
        RuleEngine.@inference begin
            RuleEngine.set_inference_strategy!(:order)
            RuleEngine.activate(rules)
            RuleEngine.@posit p(1)
            RuleEngine.start_inference()
            @test fired == [:second_redefined, :first]
        end

        # :depth runs the newest rule instance first, and :breadth the oldest, including
        # instances added in the same cycle
        rules = RuleEngine.Ruleset(:recency)
        RuleEngine.@rule (x, rules) begin
            p(_x)
            =>
            push!(fired, (:x, _x))
        end
        RuleEngine.@rule (y, rules) begin
            p(_x)
            q()
            =>
            push!(fired, (:y, _x))
        end
        RuleEngine.@rule (z, rules) begin
            r()
            =>
            RuleEngine.@posit p(1)
            RuleEngine.@posit p(2)
        end
        for (strategy, expected) in ((:depth, [(:y, 2), (:x, 2), (:y, 1), (:x, 1)]),
                                     (:breadth, [(:x, 1), (:y, 1), (:x, 2), (:y, 2)]))
            # Asserted before the inference starts, or by a rule
            for start in ([F(:p, 1), F(:p, 2)], [F(:r)])
                fired = Any[]
                RuleEngine.@inference begin
                    RuleEngine.set_inference_strategy!(strategy)
                    RuleEngine.activate(rules)
                    RuleEngine.@posit q()
                    foreach(RuleEngine.assert, start)
                    RuleEngine.start_inference()
                end
                @test fired == expected
            end
        end

        # Among rule instances with the same sort key, a new one goes after the others, or
        # before them if when_equal is :before. Retracting a fact removes its instances
        # from the middle of the queue.
        rules = RuleEngine.Ruleset(:ties)
        RuleEngine.@rule (a, rules) begin
            p(_x)
            =>
            push!(fired, (:a, _x))
        end
        RuleEngine.@rule (b, rules) begin
            p(_x)
            =>
            push!(fired, (:b, _x))
        end
        for (when_equal, expected) in ((:after, [(:a, 1), (:a, 3), (:b, 1), (:b, 3)]),
                                       (:before, [(:a, 3), (:a, 1), (:b, 3), (:b, 1)]))
            fired = Any[]
            RuleEngine.@inference begin
                RuleEngine.set_inference_strategy!(:order, when_equal)
                RuleEngine.activate(rules)
                RuleEngine.start_inference()
                RuleEngine.@posit p(1)
                p_2 = RuleEngine.@posit p(2)
                RuleEngine.@posit p(3)
                RuleEngine.retract(p_2)
                @test length(only(values(RuleEngine.active_inference().agenda))) == 4
                RuleEngine.start_inference()
            end
            @test fired == expected
        end

        # A join is indexed by the variables both sides bind. Values in the same set must
        # still be compared: 1 and 1.0 join, but true and 1, which hash alike, do not.
        rules = RuleEngine.Ruleset(:hashed)
        RuleEngine.@rule (pair, rules) begin
            p(_x)
            q(_x, _y)
            =>
            push!(fired, (_x, _y))
        end
        fired = Any[]
        RuleEngine.@inference begin
            RuleEngine.set_inference_strategy!(:breadth)
            RuleEngine.activate(rules)
            RuleEngine.start_inference(iterations=0)
            foreach(RuleEngine.assert, [F(:q, 1.0, :a), F(:q, true, :b), F(:q, 2, :c)])
            foreach(RuleEngine.assert, [F(:p, 1), F(:p, true), F(:p, 3)])
            RuleEngine.assert(F(:q, 1, :d))
            join_node = only(RuleEngine.active_inference().rule_nodes).join_node
            @test join_node.memory.key_variables == [:_x]
            RuleEngine.start_inference()
        end
        @test fired == [(1, :a), (true, :b), (1, :d)]

        # When a retraction makes no(...) hold, the left match it passes on does not join
        # with the retracted fact, as the match node that feeds both join nodes removes the
        # fact from both before passing on the removal
        rules = RuleEngine.Ruleset(:no_then_join)
        RuleEngine.@rule (never, rules) begin
            p(_x)
            no(b(_x))
            b(_x)
            =>
            push!(fired, _x)
        end
        fired = Any[]
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            @test length(only(values(inference.match_index[:b])).successors) == 2
            RuleEngine.start_inference(iterations=0)
            RuleEngine.@posit p(1)
            b_1 = RuleEngine.@posit b(1)
            seq = inference.next_instance_seq
            RuleEngine.retract(b_1)
            @test inference.next_instance_seq == seq # no instance, even for a moment
            RuleEngine.start_inference()
        end
        @test isempty(fired)

        # Quotes and backslashes in labels are escaped
        rules = RuleEngine.Ruleset(:quotes)
        RuleEngine.@rule (quoted, rules) begin
            _p = p("al", _x:(_x != "a\\b"))
            q(_y:(_y != "\"" * _x))
            no(r(_z != _y * "\""))
            =>
            nothing
        end
        RuleEngine.@inference begin
            RuleEngine.activate(rules)
            path, io = mktemp()
            close(io)
            RuleEngine.graph_network(path; title="\"Quotes\"")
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
        rules = RuleEngine.Ruleset(:same)
        RuleEngine.@rule (same, rules) begin
            p(_x)
            p(_x)
            =>
            push!(fired, _x)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.start_inference()
            RuleEngine.@posit p(1)
            RuleEngine.@posit p(2)
            @test length(only(values(inference.agenda))) == 2
            RuleEngine.start_inference()
            @test sort(fired) == [1, 2]
            @test length(only(values(inference.match_index))) == 1
        end

        # A constraint that throws an error, or returns something other than a Bool, is
        # taken to be false. Then the assertion is undone and a ConstraintError thrown.
        rules = RuleEngine.Ruleset(:errors)
        RuleEngine.@rule (number, rules) begin
            n(_x)
            =>
            nothing
        end
        RuleEngine.@rule (third, rules) begin
            n(_x:(_x % 3 == 0))
            =>
            nothing
        end
        RuleEngine.@rule (unblocked, rules) begin
            n(_x)
            no(blocked(_y > _x))
            =>
            nothing
        end
        RuleEngine.@rule (truthy, rules) begin
            t(_x:(_x + 1))
            =>
            nothing
        end
        thrown(f) = try f(); nothing catch e e end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.start_inference()
            RuleEngine.@posit n(3)
            agenda() = sort(string.(only(values(inference.agenda))))
            before = agenda()
            @test length(before) == 3
            for (fact, exception) in ((:(n(foo)), MethodError),
                                      (:(blocked(foo)), MethodError),
                                      (:(t(1)), TypeError))
                e = thrown(() -> RuleEngine.assert(fact.args[1], fact.args[2:end]...))
                @test e isa RuleEngine.ConstraintError
                @test e.exception isa exception
                @test startswith(sprint(showerror, e),
                                 "ConstraintError: a constraint threw an error while " *
                                 "asserting $fact, so it was not asserted:\n")
                @test facts(inference) == Set([F(:n, 3)])
                @test agenda() == before
                @test isnothing(inference.constraint_error)
            end
            # Matching still works after an error
            RuleEngine.@posit n(6)
            @test length(agenda()) == 6
        end

        # A constraint that throws while a ruleset is matched against working memory
        # leaves it active, with the constraint taken to be false
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.@posit n(foo)
            e = thrown(() -> RuleEngine.activate(rules))
            @test e isa RuleEngine.ConstraintError
            @test e.context == "while activating rule third"
            @test length(inference.rule_nodes) == 4
            RuleEngine.start_inference()
            @test inference.cycle == 2 # number and unblocked
        end

        # A rule activated after facts are asserted counts only the facts with its
        # pattern's predicate for all(...)
        fired = Any[]
        rules = RuleEngine.Ruleset(:all_later)
        RuleEngine.@rule (all_positive, rules) begin
            all(p(_x:(_x > 0)))
            =>
            push!(fired, :all_positive)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.@posit p(1)
            RuleEngine.@posit other(1)
            RuleEngine.activate(rules)
            @test only(inference.match_index[:p]).n[] == 1
            RuleEngine.start_inference()
            @test fired == [:all_positive]
        end

        # Activating a ruleset again only activates the rules added to it since, and
        # asserts its initial facts again
        fired = Any[]
        rules = RuleEngine.Ruleset(:again)
        RuleEngine.@rule (first, rules) begin
            n(_x)
            =>
            push!(fired, (:first, _x))
        end
        RuleEngine.@facts (initial, rules) begin
            n(1)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.activate(rules)
            @test length(inference.rule_nodes) == 1
            RuleEngine.start_inference()
            @test fired == [(:first, 1)]
            RuleEngine.retract(only(values(inference.working_memory)))
            RuleEngine.@rule (second, rules) begin
                n(_x)
                =>
                push!(fired, (:second, _x))
            end
            RuleEngine.activate(rules)
            @test [node.rule.name for node in inference.rule_nodes] == [:first, :second]
            RuleEngine.start_inference()
            @test fired[2:end] == [(:second, 1), (:first, 1)]
        end

        # Undoing a failed assertion puts the agenda back as it was: rule instances keep
        # their places, and a rule that has already run is not added again
        fired = Any[]
        rules = RuleEngine.Ruleset(:undo)
        RuleEngine.@rule (unblocked, rules) begin
            n(_x)
            no(blocked(_))
            =>
            push!(fired, _x)
        end
        RuleEngine.@rule (even, rules) begin
            blocked(_y:(_y % 2 == 0))
            =>
            nothing
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.start_inference()
            RuleEngine.@posit n(1)
            RuleEngine.start_inference()
            @test fired == [1]
            RuleEngine.@posit n(2)
            RuleEngine.@posit n(3)
            agenda() = string.(only(values(inference.agenda)))
            before = agenda()
            @test length(before) == 2
            matches = Set(first(inference.rule_nodes).matches)
            seq = inference.next_instance_seq
            # blocked(foo) blocks every instance, then even's constraint throws
            @test_throws RuleEngine.ConstraintError RuleEngine.@posit blocked(foo)
            @test agenda() == before
            @test Set(first(inference.rule_nodes).matches) == matches # in any order
            @test inference.next_instance_seq == seq
            @test isnothing(inference.agenda_log)
            RuleEngine.start_inference()
            @test fired == [1, 3, 2]
        end

        # Rules whose constraints are written the same way, but use different values, do
        # not share a match node
        fired = Any[]
        rules = RuleEngine.Ruleset(:limits)
        let limit = 3
            RuleEngine.@rule (above_3, rules) begin
                p(_x > limit)
                =>
                push!(fired, (limit, _x))
            end
        end
        let limit = 100
            RuleEngine.@rule (above_100, rules) begin
                p(_x > limit)
                =>
                push!(fired, (limit, _x))
            end
        end
        RuleEngine.@inference begin
            RuleEngine.activate(rules)
            RuleEngine.@posit p(5)
            RuleEngine.start_inference()
            @test fired == [(3, 5)]
            @test length(only(values(RuleEngine.active_inference().match_index))) == 2
        end

        # A ruleset sees the facts that were asserted before it was activated, including
        # another ruleset's initial facts, and can be activated after the inference starts.
        function double_rules(name)
            rules = RuleEngine.Ruleset()
            RuleEngine.@rule (double, rules) begin
                p(_x)
                =>
                RuleEngine.@posit q(_x, $name)
            end
            RuleEngine.@rule (start, rules) begin
                =>
                RuleEngine.@posit started($name)
            end
            RuleEngine.@rule (none, rules) begin
                no(blocked())
                =>
                RuleEngine.@posit unblocked($name)
            end
            return rules
        end
        initial = RuleEngine.Ruleset()
        RuleEngine.@facts (initial, initial) begin
            p(1)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.@posit p(2)
            RuleEngine.activate(initial)
            RuleEngine.activate(double_rules(:before))
            RuleEngine.start_inference()
            # The second ruleset shares the first one's match and join nodes for p(_x)
            RuleEngine.activate(double_rules(:after))
            RuleEngine.@posit p(3)
            RuleEngine.start_inference()
            @test facts(inference) ==
                  Set([F(:p, 1), F(:p, 2), F(:p, 3),
                       F(:started, :before), F(:started, :after),
                       F(:unblocked, :before), F(:unblocked, :after),
                       (F(:q, i, name) for i in 1:3, name in (:before, :after))...])
        end

        # The name nothing means the value nothing in patterns, @facts, and @posit, and
        # does not match the symbol :nothing
        rules = RuleEngine.Ruleset(:nothing)
        RuleEngine.@facts (initial, rules) begin
            p(1, nothing)
            p(2, _)
            p(3, value)
        end
        RuleEngine.@rule (empty, rules) begin
            p(_x, nothing)
            =>
            RuleEngine.@posit empty(_x, nothing)
        end
        @test rules.rules[1].preconditions[1].match_pattern == Pattern(:p, (:_x, nothing))
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.@posit p(4, nothing)
            RuleEngine.assert(F(:p, 5, :nothing))
            RuleEngine.start_inference()
            @test Set(f for f in facts(inference) if f.predicate === :empty) ==
                  Set([F(:empty, 1, nothing), F(:empty, 2, nothing),
                       F(:empty, 4, nothing)])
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

    @testset "Engine fields" begin
        facts(inference) = Set(assertion.fact for assertion in values(inference.working_memory))
        person(; fields...) = Fact(:person, values(fields))

        # Rules join facts with fields to positional facts and to each other.
        rules = RuleEngine.Ruleset(:fields)
        RuleEngine.@rule (adult, rules) begin
            _p = person(name=_n, age=_a >= 18)
            =>
            RuleEngine.@posit adult(_n, $(_p[:age]))
        end
        RuleEngine.@rule (minor, rules) begin
            person(age=_a < 18, name=_n)
            parent(_x, _n)
            person(name=_x, city=_c)
            =>
            RuleEngine.@posit lives(name=_n, city=_c)
        end
        RuleEngine.@rule (no_city, rules) begin
            person(name=_n)
            no(person(name=_n, city=_))
            =>
            RuleEngine.@posit homeless(_n)
        end
        RuleEngine.@facts (initial, rules) begin
            person(name=bob, age=42, city="Leeds")
            person(name=al, age=17)
            parent(bob, al)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.start_inference()
            @test facts(inference) == Set([person(name=:bob, age=42, city="Leeds"),
                                           person(name=:al, age=17),
                                           Fact(:parent, (:bob, :al)),
                                           Fact(:adult, (:bob, 42)),
                                           Fact(:lives, (name=:al, city="Leeds")),
                                           Fact(:homeless, (:al,))])

            # Asserting the same fact with its fields in another order finds the first.
            n_facts = length(inference.working_memory)
            a = RuleEngine.@posit person(age=17, name=al)
            @test a.fact == person(name=:al, age=17)
            @test a in values(inference.working_memory)
            @test length(inference.working_memory) == n_facts

            # A field set to nothing is still a field, which no(...) sees.
            n = 20
            tim = RuleEngine.@posit person(name=tim, age=$(n + 1), city=nothing)
            RuleEngine.start_inference()
            @test Fact(:adult, (:tim, 21)) in facts(inference)
            @test Fact(:homeless, (:tim,)) ∉ facts(inference)

            # Replacing a fact matches its new fields, and retraction unmatches it.
            tim = RuleEngine.@replace tim person(name=tim, age=$n)
            @test tim.fact == person(name=:tim, age=20)
            RuleEngine.start_inference()
            @test Fact(:homeless, (:tim,)) in facts(inference)
            RuleEngine.retract(tim)
            @test person(name=:tim, age=20) ∉ facts(inference)
            @test RuleEngine.assert(:person; name=:sue, age=30).fact ==
                  person(name=:sue, age=30)
            @test_throws ArgumentError RuleEngine.assert(:person, :sue; age=30)
        end

        # Patterns that differ only in the order of their fields share a match node.
        rules = RuleEngine.Ruleset(:sharing)
        RuleEngine.@rule (one, rules) begin
            person(name=_n, age=_a)
            =>
            nothing
        end
        RuleEngine.@rule (two, rules) begin
            person(age=_a, name=_n)
            =>
            nothing
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            @test length(inference.match_index[:person]) == 1
        end

        # A rule can modify the fact it matched, which matches it again.
        rules = RuleEngine.Ruleset(:modify)
        RuleEngine.@rule (birthday, rules) begin
            _p = person(name=_n, age=_a < 3)
            =>
            RuleEngine.@modify _p age=$(_a + 1)
        end
        RuleEngine.@facts (initial, rules) begin
            person(name=bob, age=0, city="Leeds")
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.start_inference()
            @test facts(inference) == Set([person(name=:bob, age=3, city="Leeds")])
            @test inference.cycle == 3
        end

        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            bob = RuleEngine.@posit person(name=bob, age=42, city="Leeds")

            # Fields can be separated by spaces, by commas, or follow a semicolon, and
            # are changed or added. Their values are written as for @posit.
            city = "York"
            bob = RuleEngine.@modify bob age=43 city=$city
            @test bob.fact == person(name=:bob, age=43, city="York")
            bob = RuleEngine.@modify(bob, job=cook, city=_)
            @test bob.fact == person(name=:bob, age=43, city=nothing, job=:cook)
            _a = 50
            bob = RuleEngine.@modify(bob; age=_a, spouse=nothing)
            @test bob.fact == person(name=:bob, age=50, city=nothing, job=:cook,
                                     spouse=nothing)
            @test facts(inference) == Set([bob.fact])

            # Modifying a fact into one that is already asserted returns that assertion.
            al = RuleEngine.@posit person(name=al, age=17)
            @test RuleEngine.@modify(bob, name=al, age=17, city=_, job=_, spouse=_).fact ==
                  person(name=:al, age=17, city=nothing, job=nothing, spouse=nothing)
            sue = RuleEngine.@posit person(name=sue, age=17)
            @test RuleEngine.@modify(sue, name=al) === al
            @test facts(inference) == Set([al.fact, person(name=:al, age=17, city=nothing,
                                                           job=nothing, spouse=nothing)])

            # A fact with positional arguments can't be modified, nor can a field be given
            # a value that is not allowed, and the assertion is left in working memory.
            parent = RuleEngine.@posit parent(bob, al)
            @test_throws ArgumentError RuleEngine.@modify parent age=1
            @test_throws ArgumentError RuleEngine.modify(al; _x=1)
            @test_throws ArgumentError RuleEngine.modify(al; age=[1])
            @test parent in values(inference.working_memory)
            @test al in values(inference.working_memory)
        end

        # Malformed fields are errors when the macro is expanded.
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
        for expr in (:(RuleEngine.@modify _p), :(RuleEngine.@modify _p 43),
                     :(RuleEngine.@modify _p age), :(RuleEngine.@modify(_p, age=1, age=2)),
                     :(RuleEngine.@modify _p f(x)=1), :(RuleEngine.@modify(_p; age)))
            @test expansion_error(expr) isa ArgumentError
        end
    end

    @testset "Templates" begin
        facts(inference) = Set(assertion.fact for assertion in values(inference.working_memory))
        person(; fields...) = Fact(:person, values(fields))
        Template = RuleEngine.Template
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

        # Templates keep the order of their fields for display, but not for equality.
        t = Template(:person, (:name, :age, :city), (city=nothing,))
        @test string(t) == "person(name, age, city=nothing)"
        @test t == Template(:person, (:city, :name, :age), (city=nothing,))
        @test hash(t) == hash(Template(:person, (:city, :name, :age), (city=nothing,)))
        @test t != Template(:person, (:name, :age, :city), (city="Leeds",))
        @test t != Template(:person, (:name, :age, :city), NamedTuple())
        @test t != Template(:person, (:name, :age), NamedTuple())
        @test t != Template(:people, (:name, :age, :city), (city=nothing,))
        @test Template(:p, (:a,), (a=true,)) != Template(:p, (:a,), (a=1,))
        @test_throws ArgumentError Template(:p, (:a, :a), NamedTuple())
        @test_throws ArgumentError Template(:p, (:a,), (b=1,))

        # Applying a template fills in defaults, and rejects facts that don't fit it.
        apply(fact) = RuleEngine.apply_template(t, fact)
        @test apply(person(name=:bob, age=42)) == person(name=:bob, age=42, city=nothing)
        @test apply(person(name=:bob, age=42, city="Leeds")) ==
              person(name=:bob, age=42, city="Leeds")
        @test apply(person(age=42, name=:bob, city=1)) === person(age=42, name=:bob, city=1)
        @test_throws ArgumentError apply(person(name=:bob))
        @test_throws ArgumentError apply(person(name=:bob, age=42, job=:cook))
        @test_throws ArgumentError apply(Fact(:person, (:bob, 42)))
        @test_throws ArgumentError apply(Fact(:person, ()))
        all_defaults = Template(:config, (:debug, :level), (debug=false, level=1))
        @test RuleEngine.apply_template(all_defaults, Fact(:config, ())) ==
              Fact(:config, (debug=false, level=1))

        # @template parses fields and defaults, which are constants as in @facts.
        rules = RuleEngine.Ruleset(:templates)
        RuleEngine.@template rules person(name, age=0, city=_, spouse=nothing, job=cook,
                                          alive=true, height=-1.5, note="none")
        template = rules.templates[:person]
        @test template.fields == (:name, :age, :city, :spouse, :job, :alive, :height, :note)
        @test template.defaults == (age=0, alive=true, city=nothing, height=-1.5, job=:cook,
                                    note="none", spouse=nothing)
        RuleEngine.@template rules person(; name, age=0)
        @test rules.templates[:person] == Template(:person, (:name, :age), (age=0,))
        @test length(rules.templates) == 1
        for clause in (:person, :(person()), :(person(;)), :(person(1)), :(person(name, name)),
                       :(person(_x)), :(person(_)), :(person(name, age=_x)),
                       :(person(name, age=1 + 1)), :(person(name, age=:bob)),
                       :(_x(name)), :(person(name, f(x)=1)), :(person(name, age=[1])))
            @test expansion_error(:(RuleEngine.@template rules $clause)) isa ArgumentError
        end

        # Activating a ruleset checks its templates against its rules, its initial facts,
        # working memory, and other rulesets, and changes nothing if they don't fit.
        function activate_error(setup, rules)
            RuleEngine.@inference begin
                inference = RuleEngine.active_inference()
                setup(inference)
                n_facts = length(inference.working_memory)
                n_rules = length(inference.rule_nodes)
                templates = copy(inference.templates)
                error = try
                    RuleEngine.activate(rules)
                    nothing
                catch e
                    e
                end
                if !isnothing(error)
                    @test length(inference.working_memory) == n_facts
                    @test length(inference.rule_nodes) == n_rules
                    @test inference.templates == templates
                end
                error
            end
        end
        none(_) = nothing
        template_rules() = let rules = RuleEngine.Ruleset()
            RuleEngine.@template rules person(name, age, city=nothing)
            rules
        end

        rules = template_rules()
        RuleEngine.@rule (typo, rules) begin
            person(nmae=_n)
            =>
            nothing
        end
        @test occursin("typo", activate_error(none, rules).msg)

        rules = template_rules()
        RuleEngine.@rule (positional, rules) begin
            person(_n, _a)
            =>
            nothing
        end
        @test activate_error(none, rules) isa ArgumentError

        rules = template_rules()
        RuleEngine.@facts (initial, rules) begin
            person(name=bob)
        end
        @test activate_error(none, rules) isa ArgumentError

        # A rule already active must fit a new template too.
        other = RuleEngine.Ruleset()
        RuleEngine.@rule (job, other) begin
            person(name=_n, job=_j)
            =>
            nothing
        end
        @test activate_error(_ -> RuleEngine.activate(other), template_rules()) isa
              ArgumentError

        # Facts already in working memory must have every field of a new template.
        @test activate_error(_ -> RuleEngine.@posit(person(name=bob, age=42)),
                             template_rules()) isa ArgumentError
        @test activate_error(_ -> RuleEngine.@posit(person(bob, 42)), template_rules()) isa
              ArgumentError
        @test activate_error(_ -> RuleEngine.@posit(person(name=bob, age=42, city=nothing)),
                             template_rules()) === nothing

        # Another ruleset's template for the predicate must be the same.
        different = RuleEngine.Ruleset()
        RuleEngine.@template different person(name, age)
        @test activate_error(_ -> RuleEngine.activate(different), template_rules()) isa
              ArgumentError
        @test activate_error(_ -> RuleEngine.activate(template_rules()),
                             template_rules()) === nothing

        # Once activated, the template fills in defaults and checks asserted facts.
        rules = template_rules()
        RuleEngine.@rule (homeless, rules) begin
            person(name=_n, city=nothing)
            =>
            RuleEngine.@posit homeless(_n)
        end
        RuleEngine.@facts (initial, rules) begin
            person(name=bob, age=42, city="Leeds")
            person(name=al, age=17)
        end
        RuleEngine.@inference begin
            inference = RuleEngine.active_inference()
            RuleEngine.activate(rules)
            RuleEngine.start_inference()
            al = person(name=:al, age=17, city=nothing)
            @test facts(inference) == Set([person(name=:bob, age=42, city="Leeds"), al,
                                           Fact(:homeless, (:al,))])
            # A fact is the same with or without its defaults.
            @test RuleEngine.@posit(person(name=al, age=17)).fact == al
            @test RuleEngine.@posit(person(name=al, age=17, city=nothing)).fact == al
            @test length(inference.working_memory) == 3
            @test RuleEngine.assert(:person; name=:sue, age=30).fact ==
                  person(name=:sue, age=30, city=nothing)

            sue = RuleEngine.@posit person(name=sue, age=30)
            n_facts = length(inference.working_memory)
            for expr in (:(RuleEngine.@posit person(name=tim)),
                         :(RuleEngine.@posit person(name=tim, age=1, job=cook)),
                         :(RuleEngine.@posit person(tim, 1)),
                         :(RuleEngine.@posit person()))
                @test_throws ArgumentError eval(expr)
            end
            # @modify and @replace check the new fact first, and keep the assertion.
            @test_throws ArgumentError RuleEngine.@modify sue job=cook
            @test_throws ArgumentError RuleEngine.@replace sue person(name=sue)
            @test_throws ArgumentError RuleEngine.@replace sue person(name=$(:_x), age=1)
            @test_throws ArgumentError RuleEngine.@replace sue person(name=sue, age=[1])
            @test sue in values(inference.working_memory)
            @test length(inference.working_memory) == n_facts
            sue = RuleEngine.@modify sue city="York"
            @test sue.fact == person(name=:sue, age=30, city="York")
            sue = RuleEngine.@replace sue person(name=sue, age=31)
            @test sue.fact == person(name=:sue, age=31, city=nothing)
        end
    end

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
        @test isnothing(RuleEngine.current_inference)
    end

    # The two versions, with positional arguments and with fields, give the same output
    @testset "Ancestors example: $file" for file in ("Ancestors.jl", "AncestorsFields.jl")
        # Run the example, entering a name on stdin
        example = load_example(file)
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
        @test isnothing(RuleEngine.current_inference)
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
            rules = RuleEngine.Ruleset(:consistency)
            RuleEngine.@rule (join2, rules) begin
                p(_x)
                q(_x, _y)
                =>
                nothing
            end
            RuleEngine.@rule (join_constraint, rules) begin
                p(_x)
                q(_z, _y > _x)
                =>
                nothing
            end
            RuleEngine.@rule (not_blocked, rules) begin
                p(_x)
                no(b(_x))
                =>
                nothing
            end
            RuleEngine.@rule (all_bigger, rules) begin
                p(_x)
                all(q(_, _y:(_y > _x)))
                =>
                nothing
            end
            RuleEngine.@rule (none_first, rules) begin
                no(b(_))
                q(_x, _)
                =>
                nothing
            end
            RuleEngine.@rule (all_first, rules) begin
                all(p(_x:(_x > 0)))
                =>
                nothing
            end
            RuleEngine.@rule (same_twice, rules) begin
                p(_x)
                p(_y > _x)
                =>
                nothing
            end
            # Throws a ConstraintError for q(bad, ...)
            RuleEngine.@rule (throws, rules) begin
                q(_x:(_x % 2 == 0), _)
                =>
                nothing
            end
            RuleEngine.@rule (bound, rules) begin
                _f = p(_x)
                no(q(_x, _x))
                =>
                nothing
            end
            RuleEngine.@rule (empty, rules) begin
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
            inference = RuleEngine.Inference()
            RuleEngine.@inference inference begin
                for step in 0:steps
                    step == activate_at && catch_constraint_error(() -> RuleEngine.activate(rules))
                    step == start_at && RuleEngine.start_inference(iterations=0)
                    if rand(rng) < 0.65 || isempty(inference.working_memory)
                        catch_constraint_error(() -> RuleEngine.assert(random_fact(rng)))
                    else
                        RuleEngine.retract(rand(rng, collect(values(inference.working_memory))))
                    end
                end
                activate_at > steps && catch_constraint_error(() -> RuleEngine.activate(rules))
                RuleEngine.start_inference(iterations=0)
            end
            # Build an inference from scratch: the facts, then the rules
            fresh = RuleEngine.Inference()
            RuleEngine.@inference fresh begin
                foreach(RuleEngine.assert, [a.fact for a in values(inference.working_memory)])
                catch_constraint_error(() -> RuleEngine.activate(rules))
                RuleEngine.start_inference(iterations=0)
            end
            # The agenda holds an instance for each match of each rule node, which the rule
            # node records
            agenda_consistent = all(inference.rule_nodes) do node
                instances = (i for queue in values(inference.agenda) for i in queue)
                Set(i.match for i in instances if i.rule_node === node) ==
                    Set(node.matches) == Set(keys(node.instances))
            end
            return rule_matches(inference) == rule_matches(fresh) && agenda_consistent &&
                   indexes_consistent(inference),
                   errors
        end

        # Return whether every node's indexes hold exactly its matches
        function indexes_consistent(inference)
            indexed(index) = [m for bucket in values(index) for m in bucket]
            same(index, node) = (all(!isempty, values(index)) &&
                                 sort(string.(indexed(index))) == sort(string.(node.matches)))
            match_nodes = reduce(vcat, collect(values(inference.match_index)); init=[])
            join_nodes = Set{RuleEngine.JoinNode}()
            pending = Any[inference.initial_join]
            while !isempty(pending)
                node = pop!(pending)
                node isa RuleEngine.JoinNode && node !== inference.initial_join &&
                    push!(join_nodes, node)
                append!(pending, node.successors)
            end
            binding_nodes = filter(node -> node isa RuleEngine.BindingJoinNode, join_nodes)
            all(node -> Set(values(node.by_assertion)) == Set(node.matches), match_nodes) &&
                all(node -> same(node.by_right, node) && same(node.by_left, node),
                    binding_nodes) &&
                all(node -> memory_consistent(node.memory.left, node.memory, node.left) &&
                            memory_consistent(node.memory.right, node.memory, node.right),
                    join_nodes)
        end

        # Return whether one side of a join memory holds exactly the input node's matches,
        # each under its key, and in the input node's order
        function memory_consistent(side, memory, input)
            order = Dict(m => i for (i, m) in enumerate(input.matches))
            all(side) do (key, bucket)
                !isempty(bucket) &&
                    all(m -> isequal(RuleEngine.join_key(memory, m), key), bucket) &&
                    issorted([get(order, m, 0) for m in bucket])
            end && Set(m for bucket in values(side) for m in bucket) == Set(input.matches)
        end

        results = [trial(seed) for seed in 1:500]
        @test isempty([seed for (seed, (consistent, _)) in enumerate(results)
                       if !consistent])
        @test sum(last, results) > 0 # failed assertions were undone
    end
end
