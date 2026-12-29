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

using Retiform
using Random
using Test

@testset "Retiform.jl" begin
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
        # A symbol that doesn't begin with an underscore is checked without allocating
        isvariable(:classify)
        @test (@allocated isvariable(:classify)) == 0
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
        # Checking a fact of plain symbols doesn't allocate
        step = Fact(:step, (:classify,))
        isfact(step)
        @test (@allocated isfact(step)) == 0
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

    @testset "$T display" for T in (Fact, Pattern, Retiform.Pragma)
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
        @test Retiform.Assertion(1, Fact(:person, (name=:bob,))).fact ==
              Fact(:person, (name=:bob,))
        @test_throws ArgumentError Retiform.Assertion(1, Fact(:person, (name=:_x,)))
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

    @testset "Goals" begin
        pattern = Pattern(:bad_mood, (:_who,))
        goal = Retiform.Goal(-3, pattern)
        @test goal.seq == -3
        @test goal.pattern == pattern
        @test string(goal) == "g-3"
        @test repr("text/plain", goal) == "g-3: bad_mood(_who)"
        # A goal's sequence number is negative, so it never equals a fact's
        @test_throws ArgumentError Retiform.Goal(1, pattern)
        @test_throws ArgumentError Retiform.Goal(0, pattern)
        # A match keeps its goal apart from its assertions, which stay a tuple of
        # assertions alone, and shows it after them
        f1 = Assertion(1, Fact(:p, (1,)))
        m = Retiform.Match([f1], Retiform.null_bindings, goal)
        @test fieldtype(Retiform.Match, :assertions) == Tuple{Vararg{Assertion}}
        @test m.assertions == (f1,) && m.goal === goal
        @test isnothing(Retiform.Match([f1], Retiform.null_bindings).goal)
        @test isnothing(Retiform.null_match.goal)
        @test string(m) == "([f-1, g-3], {})"
        @test m == Retiform.Match((f1,), Retiform.null_bindings, goal)
        @test isequal(m, Retiform.Match((f1,), Retiform.null_bindings, goal))
        @test hash(m) == hash(Retiform.Match((f1,), Retiform.null_bindings, goal))
        @test m != Retiform.Match([f1], Retiform.null_bindings)
        @test !isequal(m, Retiform.Match([f1], Retiform.null_bindings))
        @test m != Retiform.Match([f1], Retiform.null_bindings, Retiform.Goal(-4, pattern))
        @test length(Set([m, Retiform.Match([f1], Retiform.null_bindings)])) == 2
        # The keys count the goal after the assertions. A goal match is the right match of a
        # backward rule's first join, whose left match is the null match.
        g = Retiform.Match((), Retiform.null_bindings, goal)
        @test Retiform.right_seq(g) == -3
        @test Retiform.match_key(g) == [-3]
        @test Retiform.left_key(g) == Retiform.match_key(Retiform.null_match) == []
        @test Retiform.right_seq(m) == 1
        @test Retiform.match_key(m) == [1, -3]
        @test Retiform.left_key(m) == Retiform.match_key(g) == [-3]
        @test Retiform.right_seq(Retiform.Match([f1], Retiform.null_bindings)) == 1
    end

    @testset "Bindings" begin
        x = Retiform.extend(Retiform.null_bindings, :_x, 1)
        xy = Retiform.extend(x, :_y, :al)
        @test isempty(Retiform.null_bindings)
        @test !haskey(x, :_y)
        @test xy[:_x] == 1
        @test xy[:_y] == :al
        @test Set(keys(xy)) == Set([:_x, :_y])
        @test xy == Retiform.extend(Retiform.extend(Retiform.Bindings(), :_y, :al), :_x, 1)
        @test_throws KeyError x[:_y]
        @test_throws ArgumentError Retiform.extend(x, :_x, 2)
        for s in (:bob, :_, :__)
            @test_throws ArgumentError Retiform.extend(x, s, 2)
        end
    end

    @testset "Matches" begin
        a = [Assertion(i, Fact(:p, (i,))) for i in 1:3]
        match(assertions) = Retiform.Match(assertions, Retiform.null_bindings)
        # A joined match's left key is the key of the left match it was joined from: its
        # assertions without the first
        @test Retiform.match_key(match(a)) == [1, 2, 3]
        @test Retiform.left_key(match(a)) == Retiform.match_key(match(a[2:3])) == [2, 3]
        @test Retiform.left_key(match(a[1:1])) == Retiform.match_key(match(a[1:0])) == []

        bindings = Retiform.extend(Retiform.null_bindings, :_x, 1)
        @test string(Retiform.Match(a[1:2], bindings)) == "([f-1, f-2], {_x=>1(Int64)})"
        @test string(Retiform.null_match) == "([], {})"

        # Equal matches are one set entry, whatever order their variables were bound in.
        xy = Retiform.extend(bindings, :_y, NaN)
        yx = Retiform.extend(Retiform.extend(Retiform.null_bindings, :_y, NaN), :_x, 1)
        @test match(a) == match(copy(a))
        @test isequal(Retiform.Match(a, xy), Retiform.Match(a, yx))
        @test length(Set([Retiform.Match(a, xy), Retiform.Match(a, yx)])) == 1
        @test match(a) != match(a[1:2])
        @test match(a) != match(reverse(a))
        @test match(a) != Retiform.Match(a, bindings)

        # A match does not change with the vector it was made from.
        assertions = a[1:2]
        m = match(assertions)
        push!(assertions, a[3])
        @test m == match(a[1:2])
    end

    @testset "Counts" begin
        match(i) = Retiform.Match([Assertion(i, Fact(:p, (i,)))], Retiform.null_bindings)
        counts = Retiform.Counts()
        @test counts[match(1)] == 0
        @test Retiform.increment!(counts, match(1)) == 1
        @test Retiform.increment!(counts, match(1)) == 2
        @test counts[match(1)] == 2
        @test counts[match(2)] == 0
        @test Retiform.decrement!(counts, match(1)) == 1
        @test Retiform.decrement!(counts, match(1)) == 0
        @test isempty(counts.table)

        # A failed decrement leaves the count unchanged.
        @test_throws ErrorException Retiform.decrement!(counts, match(1))
        @test counts[match(1)] == 0

        Retiform.increment!(counts, match(1))
        @test delete!(counts, match(1)) === counts
        @test counts[match(1)] == 0
    end

    @testset "Unify" begin
        unify(p, f, bindings...) = Retiform.unify(Pattern(:p, p), Fact(:p, f), bindings...)
        x = Retiform.extend(Retiform.null_bindings, :_x, :bob)

        # Constants and wildcards match without binding anything.
        for (p, f) in (((), ()), ((:bob, "al", 1), (:bob, "al", 1)), ((1,), (1.0,)),
                       ((NaN,), (NaN,)), ((:_, :_), (:bob, :al)),
                       ((:bob, :__), (:bob, :al, 1)))
            @test unify(p, f) == Retiform.null_bindings
        end
        for (p, f) in (((:bob,), (:al,)), ((:bob,), ("bob",)), ((true,), (1,)),
                       ((0.0,), (-0.0,)), ((), (:bob,)), ((:bob,), (:bob, :al)),
                       ((:bob, :al), (:bob,)), ((:bob, :__), (:bob,)))
            @test unify(p, f) === nothing
        end
        @test Retiform.unify(Pattern(:p, (:bob,)), Fact(:q, (:bob,))) === nothing
        # A positional pattern does not match a fact with fields, even by position.
        @test Retiform.unify(Pattern(:p, (:_x, :_y)), Fact(:p, (a=1, b=2))) === nothing
        @test Retiform.unify(Pattern(:p, (:__,)), Fact(:p, (a=1,))) === nothing

        # Variables are bound once, and must then match their value.
        @test unify((:_x, :al), (:bob, :al)) == x
        @test unify((:_x, :_x), (:bob, :bob)) == x
        @test unify((:_x, :_x), (:bob, :al)) === nothing
        @test unify((:_x, :_x), (1, true)) === nothing
        @test unify((:_x, :_x), (1, 1.0)) !== nothing
        @test unify((:_x, :_y), (:bob, :al), x) == Retiform.extend(x, :_y, :al)
        @test unify((:_x,), (:al,), x) === nothing
        @test length(x) == 1

        @test_throws ArgumentError unify((:__, :al), (:bob, :al))
    end

    @testset "Unify fields" begin
        unify(p, f, bindings...) = Retiform.unify(Pattern(:p, p), Fact(:p, f), bindings...)
        bind(pairs...) = foldl((b, (v, x)) -> Retiform.extend(b, v, x), pairs;
                               init=Retiform.null_bindings)
        bob = (name=:bob, age=42, city="Leeds", spouse=nothing)

        # Fields match by name, in any order, and the fact may have more fields.
        @test unify((name=:bob,), bob) == Retiform.null_bindings
        @test unify((city="Leeds", name=:bob), bob) == Retiform.null_bindings
        @test unify((age=42.0, spouse=nothing), bob) == Retiform.null_bindings
        @test unify((name=:_, age=:_), bob) == Retiform.null_bindings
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
        @test Retiform.unify(Pattern(:p, (name=:bob,)), Fact(:q, bob)) === nothing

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
        kinds = Retiform.argument_kinds(pattern)
        @test Retiform.unify(pattern, Fact(:p, bob), Retiform.null_bindings, kinds) ==
              bind(:_n => :bob)

        @test_throws ArgumentError unify((name=:__,), bob)
    end

    @testset "Unify goals" begin
        P = Pattern
        bind(pairs...) = foldl((b, (v, x)) -> Retiform.extend(b, v, x), pairs;
                               init=Retiform.null_bindings)
        # A rule's goal binds its variables to the constants of a posted goal
        @test Retiform.unify_goal(P(:bad_mood, (:_name,)), P(:bad_mood, (:alison,))) ==
              bind(:_name => :alison)
        @test Retiform.unify_goal(P(:bad_mood, (:_name,)), P(:bad_mood, (:_who,))) ==
              Retiform.null_bindings
        @test isnothing(Retiform.unify_goal(P(:lecturing, (:alison,)),
                                            P(:lecturing, (:bob,))))
        @test isnothing(Retiform.unify_goal(P(:p, (:_x, :_x)), P(:p, (1, 2))))
        @test Retiform.unify_goal(P(:p, (:_x, :_x)), P(:p, (1, 1.0))) == bind(:_x => 1)
        @test isnothing(Retiform.unify_goal(P(:p, (:_x,)), P(:q, (1,))))
        @test isnothing(Retiform.unify_goal(P(:p, (:_x,)), P(:p, (1, 2))))
        @test Retiform.unify_goal(P(:p, (:_x, :__)), P(:p, (1, 2, 3))) == bind(:_x => 1)
        @test Retiform.unify_goal(P(:p, (:_x, :_)), P(:p, (:_, 2))) == Retiform.null_bindings
        # Fields are compared by name, and a field the goal lacks is no constraint
        @test Retiform.unify_goal(P(:person, (name=:_n, age=:_a)), P(:person, (name=:bob,))) ==
              bind(:_n => :bob)
        @test isnothing(Retiform.unify_goal(P(:person, (name=:al,)), P(:person, (name=:bob,))))
        @test isnothing(Retiform.unify_goal(P(:person, (name=:_n,)), P(:person, (:bob,))))

        # Substituting bound variables, and keeping the others
        @test Retiform.substitute(P(:q, (:_x, :_y)), bind(:_x => 1)) == P(:q, (1, :_y))
        @test Retiform.substitute(P(:q, (a=:_x, b=:_)), bind(:_x => 1)) == P(:q, (a=1, b=:_))

        # Goals the same up to the names of their variables are the same canonical goal
        @test Retiform.canonical_goal(P(:a, (:_y, :b, :_y))) ==
              Retiform.canonical_goal(P(:a, (:_z, :b, :_z))) == P(:a, (:_g1, :b, :_g1))
        @test Retiform.canonical_goal(P(:a, (x=:_q, y=:_r))) == P(:a, (x=:_g1, y=:_g2))
        @test Retiform.canonical_goal(P(:a, (:_y, :_z))) != Retiform.canonical_goal(P(:a, (:_y, :_y)))

        # A ground pattern has no variables or wildcards
        @test Retiform.isground(P(:a, (1, :b)))
        @test Retiform.isground(P(:a, (x=1,)))
        @test !Retiform.isground(P(:a, (:_x,)))
        @test !Retiform.isground(P(:a, (x=:_,)))
        @test !Retiform.isground(P(:a, (1, :__)))
    end

    @testset "Rule DSL" begin
        rules = Retiform.Ruleset(:test)
        small(x) = x < 10
        # Constraint functions take bindings, such as bind(:_x => 1)
        bind(pairs...) = foldl((b, (v, x)) -> Retiform.extend(b, v, x), pairs;
                               init=Retiform.null_bindings)

        # Constraints and actions can use local functions and variables.
        limit = 3
        Retiform.@rule (local_scope, rules, priority = 5 + 5) begin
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
        @test Retiform.apply(rule, [1, 4]) == 8

        # Each form of constraint binds the variable and is checked.
        Retiform.@rule (forms, rules) begin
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
        @test [Retiform.count_operators(only(p.clause.match_constraints))
               for p in rules.rules[end].preconditions] == [1, 1, 3, 2, 1, 2, 1]

        # Existential variables are not visible to later clauses or the action.
        Retiform.@rule (existential, rules) begin
            no(p(_x, _z))
            q(_x)
            =>
            _x
        end
        @test rules.rules[end].preconditions[1].existential === :no
        @test rules.rules[end].preconditions[2].clause.join_variables == [:_x]
        @test Retiform.apply(rules.rules[end], [1]) == 1

        # notany is another name for no, and any and notall are existentials too. Their
        # operators count towards a rule's specificity.
        Retiform.@rule (existentials, rules) begin
            notany(p(_x, _z))
            any(q(_x, _z > 1))
            notall(r(_z:(_z < 2 || _z > 5)))
            s(_x)
            =>
            _x
        end
        @test [p.existential for p in rules.rules[end].preconditions] ==
              [:no, :any, :notall, nothing]
        @test rules.rules[end].preconditions[4].clause.join_variables == [:_x]
        @test [Retiform.count_operators(:($e(p(_x > 1, _y:(_y < 2 || _y > 5)))))
               for e in (:no, :notany, :any, :all, :notall)] == fill(4, 5)

        # A join function takes the joined bindings, and only looks up the variables its
        # constraint uses. The join variables still include the assertion variable.
        Retiform.@rule (joins, rules) begin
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
        @test Retiform.apply(rules.rules[end], [1, 2, 3, 4]) == (1, 2, 3, 4)

        Retiform.@rule (backward, rules) begin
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

        # A ruleset with a backward rule can be activated. Its goal gets a goal match node,
        # which is kept apart from the match nodes that facts reach.
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            @test only(inference.goal_index[:g]).precondition.goal
            @test !any(node.precondition.goal
                       for nodes in values(inference.match_index) for node in nodes)
            @test isempty(inference.goals) && isempty(inference.backward_agenda)
            mktempdir() do dir
                path = joinpath(dir, "rules.dot")
                Retiform.graph_network(path)
                dot = read(path, String)
                @test contains(dot, "shape=house") && contains(dot, "shape=hexagon")
            end
        end

        Retiform.@facts (initial, rules) begin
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
                       :(p(_x:(_x < _y))), :(p(__, 1)), :(no(p(_x, __, _))),
                       :(any(p(_x), q(_x))), :(notall()), :(notany(p(_x), q(_x))))
            rule = :(Retiform.@rule (r, rules) begin
                $clause
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end
        # A rule needs => before its actions, or <= before its goals
        e = expansion_error(:(Retiform.@rule (r, rules) begin
            p(_x)
        end))
        @test e isa ArgumentError && contains(e.msg, "Neither <= nor =>")
        # A backward rule has exactly one goal, which is a plain pattern
        for goals in ((:(p(_x)), :(q(_x))), (:(no(p(_x))),), (:(_f = p(_x)),), (:(p(_x > 1)),))
            rule = :(Retiform.@rule (r, rules) begin
                $(goals...)
                <=
                r(_x)
            end)
            @test expansion_error(rule) isa ArgumentError
        end
        Retiform.@rule (backward, rules) begin
            p(_x)
            <=
            r(_x)
            =>
            nothing
        end
        @test rules.rules[end].direction === :backward && rules.rules[end].preconditions[1].goal
        # A constraint can't use a variable of a later clause, or of an existential one
        for clauses in ((:(p(_x > _y)), :(q(_y))), (:(no(p(_z))), :(q(_x > _z))))
            rule = :(Retiform.@rule (r, rules) begin
                $(clauses...)
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end

        for clause in (:(p(_x)), :(p(1 + 1)), :(p(:bob)), :bob)
            facts = :(Retiform.@facts (f, rules) begin
                $clause
            end)
            @test expansion_error(facts) isa ArgumentError
        end
    end

    @testset "Rule DSL fields" begin
        rules = Retiform.Ruleset(:fields)
        bind(pairs...) = foldl((b, (v, x)) -> Retiform.extend(b, v, x), pairs;
                               init=Retiform.null_bindings)

        # Fields can have constants, wildcards, nothing, variables, and constraints, and
        # can follow a semicolon. They are sorted by name.
        Retiform.@rule (fields, rules) begin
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
        Retiform.@rule (no_city, rules) begin
            person(name=_n)
            no(person(name=_n, city=_c:(_c != "Leeds")))
            =>
            _n
        end
        @test rules.rules[end].preconditions[2].existential === :no
        @test rules.rules[end].preconditions[2].match_pattern ==
              Pattern(:person, (name=:_n, city=:_c))

        Retiform.@facts (initial, rules) begin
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
            rule = :(Retiform.@rule (r, rules) begin
                $clause
                =>
                nothing
            end)
            @test expansion_error(rule) isa ArgumentError
        end
        for clause in (:(p(bob, age=1)), :(p(age=1, age=2)), :(p(_x=1)), :(p(age=_x)),
                       :(p(age=1 + 1)), :(p(age=:bob)))
            facts = :(Retiform.@facts (f, rules) begin
                $clause
            end)
            @test expansion_error(facts) isa ArgumentError
        end
        for clause in (:(p(bob, age=1)), :(p(age=1, age=2)))
            @test expansion_error(:(Retiform.@posit $clause)) isa ArgumentError
        end
    end

    @testset "Network" begin
        rules = Retiform.Ruleset(:network)
        Retiform.@rule (r, rules) begin
            p(_x > 1)
            =>
            _x
        end
        rule = only(rules.rules)
        precondition = only(rule.preconditions)
        match(i) = Retiform.Match([Assertion(i, Fact(:p, (i,)))],
                                    Retiform.extend(Retiform.null_bindings, :_x, i))
        matches() = Retiform.OrderedSet{Retiform.Match}()
        nodes() = Retiform.AbstractNode[]
        weights() = Dict{Retiform.AbstractNode, Int64}()

        # Index buckets keep their matches in order, once each, as a vector while they are
        # small and as an ordered set past that
        index = Dict{Int64, Retiform.Bucket}()
        small, large = 1:Retiform.SMALL_BUCKET, 1:Retiform.SMALL_BUCKET + 3
        foreach(i -> Retiform.add_to_bucket!(index, 1, match(i)), small)
        Retiform.add_to_bucket!(index, 1, match(1))
        @test index[1] isa Vector{Retiform.Match} && index[1] == match.(small)
        Retiform.delete_from_bucket!(index, 1, match(2))
        Retiform.delete_from_bucket!(index, 1, match(99))
        @test index[1] == match.(setdiff(small, 2))
        foreach(i -> Retiform.add_to_bucket!(index, 2, match(i)), large)
        Retiform.add_to_bucket!(index, 2, match(1))
        @test index[2] isa Retiform.OrderedSet{Retiform.Match} &&
              collect(index[2]) == match.(large)
        Retiform.delete_from_bucket!(index, 2, match(3))
        @test collect(index[2]) == match.(setdiff(large, 3))
        foreach(i -> Retiform.delete_from_bucket!(index, 1, match(i)), small)
        @test !haskey(index, 1)
        @test collect(Retiform.take_bucket!(index, 2)) == match.(setdiff(large, 3))
        @test !haskey(index, 2) && isempty(Retiform.take_bucket!(index, 2))

        match_node = Retiform.MatchNode("m1", nodes(), matches(), precondition,
                                          precondition.match_functions, Ref(0))
        join_node = Retiform.BindingJoinNode("j1", nodes(), matches(), nothing, match_node,
                                               Function[], weights())
        existential_node = Retiform.ExistentialJoinNode("e1", nodes(), matches(), join_node,
                                                          match_node, Function[], weights(),
                                                          :no, Retiform.Counts())
        rule_node = Retiform.RuleNode("r1", join_node, rule)

        Retiform.link_nodes(match_node, join_node)
        Retiform.link_nodes(join_node, rule_node)
        @test only(match_node.successors) === join_node
        @test only(join_node.successors) === rule_node

        # Matches are kept once each, in the order they were added, and are removed by value.
        for i in (3, 1, 3, 2)
            Retiform.add_match(match(i), match_node)
        end
        @test collect(match_node.matches) == [match(3), match(1), match(2)]
        Retiform.remove_match(match(1), match_node)
        Retiform.remove_match(match(4), match_node)
        @test collect(match_node.matches) == [match(3), match(2)]

        match_node.n[] += 1
        @test sprint(Retiform.print_node, match_node) ==
              "Match node: m1\n  n = 1\n  Matches:\n" *
              "    1: ([f-3], {_x=>3(Int64)})\n    2: ([f-2], {_x=>2(Int64)})\n"
        @test sprint(Retiform.print_node, join_node) == "Binding join node: j1\n"
        Retiform.add_match(match(2), existential_node)
        Retiform.increment!(existential_node.counts, match(2))
        @test sprint(Retiform.print_node, existential_node) ==
              "Existential join node: e1\n  Matches:\n    1: ([f-2], {_x=>2(Int64)})\n" *
              "  Counts:\n    ([f-2], {_x=>2(Int64)}): 1\n"
        @test sprint(Retiform.print_node, rule_node) == "Rule node: r1\n"

        instance = Retiform.RuleInstance(rule_node, rule.priority, 7, rule, match(2), (7, 1))
        @test string(instance) == "r(0:7): ([f-2], {_x=>2(Int64)})"
    end

    @testset "Inference" begin
        @test isnothing(Retiform.current_inference)
        @test_throws ErrorException Retiform.inference_next_seq!()

        # @inference makes a new current inference, returns the body's value, and restores
        # the previous inference even when the body throws an error.
        outer = Retiform.@inference begin
            inference = Retiform.active_inference()
            @test Retiform.inference_next_seq!() == 1
            @test Retiform.inference_next_seq!() == 2
            Retiform.@inference begin
                @test Retiform.active_inference() !== inference
                @test Retiform.inference_next_seq!() == 1
            end
            @test_throws DomainError Retiform.@inference throw(DomainError(0))
            @test Retiform.active_inference() === inference
            inference
        end
        @test outer isa Retiform.Inference
        @test outer.next_seq == 3
        @test isnothing(Retiform.current_inference)

        # @inference can also use a given inference.
        @test Retiform.@inference(outer, Retiform.inference_next_seq!()) == 3
        Retiform.@inference outer begin
            Retiform.set_inference_strategy!(:breadth)
            @test (outer.strategy, outer.when_equal) == (:breadth, :after)
            Retiform.set_inference_strategy!(:order, :before)
            @test (outer.strategy, outer.when_equal) == (:order, :before)
            # Unknown values are rejected, and the strategy is left unchanged
            @test_throws ArgumentError Retiform.set_inference_strategy!(:complexty)
            @test_throws ArgumentError Retiform.set_inference_strategy!(:depth, :during)
            @test (outer.strategy, outer.when_equal) == (:order, :before)
        end
        @test isnothing(Retiform.current_inference)

        # Trace output is only evaluated and printed when the trace flag is set.
        function trace_output(trace)
            mktemp() do path, io
                redirect_stdout(io) do
                    Retiform.@inference begin
                        Retiform.active_inference().trace = trace
                        Retiform.@inference_trace "cycle $(1 + 1)"
                    end
                end
                close(io)
                read(path, String)
            end
        end
        @test trace_output(true) == "cycle 2\n"
        @test trace_output(false) == ""

        # Printing
        inference = Retiform.Inference()
        for i in 1:2
            inference.working_memory[i] = Assertion(i, Fact(:p, (i,)))
        end
        rules = Retiform.Ruleset(:printing)
        Retiform.@rule (r, rules) begin
            p(_x)
            =>
            _x
        end
        rule = only(rules.rules)
        precondition = only(rule.preconditions)
        match = Retiform.Match([inference.working_memory[1]],
                                 Retiform.extend(Retiform.null_bindings, :_x, 1))
        match_node = Retiform.MatchNode("M1", Retiform.AbstractNode[],
                                          Retiform.OrderedSet([match]), precondition,
                                          precondition.match_functions, Ref(1))
        join_node = Retiform.BindingJoinNode("J2", Retiform.AbstractNode[],
                                               Retiform.OrderedSet{Retiform.Match}(),
                                               inference.initial_join, match_node, Function[],
                                               Dict{Retiform.AbstractNode, Int64}())
        rule_node = Retiform.RuleNode("R1", join_node, rule)
        push!(rule_node.matches, match)
        push!(inference.rule_nodes, rule_node)
        queue = Retiform.AgendaQueue()
        push!(queue, Retiform.RuleInstance(rule_node, 0, 1, rule, match, (1, 1)))
        inference.agenda[0] = queue
        @test sprint(Retiform.inference, inference) == """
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
        @test sprint(Retiform.wm, inference) ==
              "Working Memory: 2 entries\n  f-1: p(1)\n  f-2: p(2)\n"
        # The backward agenda, whose instances run first, is printed first, when it has any
        @test sprint(Retiform.print_agenda, inference) ==
              "Agenda: 1 priority levels\n  r(0:1): ([f-1], {_x=>1(Int64)})\n"
        backward_queue = Retiform.AgendaQueue()
        inference.backward_agenda[5] = backward_queue
        # An agenda keeps a priority's queue after it empties, which is not printed
        @test sprint(Retiform.print_agenda, inference) ==
              "Agenda: 1 priority levels\n  r(0:1): ([f-1], {_x=>1(Int64)})\n"
        push!(backward_queue, Retiform.RuleInstance(rule_node, 5, 2, rule, match, (2, 2)))
        @test sprint(Retiform.print_agenda, inference) == """
            Backward agenda: 1 priority levels
              r(5:2): ([f-1], {_x=>1(Int64)})
            Agenda: 1 priority levels
              r(0:1): ([f-1], {_x=>1(Int64)})
            """
        @test contains(sprint(Retiform.inference, inference), """
              Backward agenda: 1 priority levels
                r(5:2): ([f-1], {_x=>1(Int64)})
              Agenda: 1 priority levels
            """)
    end

    @testset "Engine" begin
        facts(inference) = Set(assertion.fact for assertion in values(inference.working_memory))
        F(predicate, arguments...) = Fact(predicate, arguments)
        @test_throws ErrorException Retiform.@posit p(1)

        # Asserting and retracting a fact don't format it, as a message for a constraint
        # error would, unless there is one
        @inference begin
            big = Fact(:big, (repeat("x", 100_000),))
            retract(Retiform.assert(big))
            @test (@allocated retract(Retiform.assert(big))) < 100_000
        end

        # Forward chaining, with constraints and actions that take several variables
        rules = Retiform.Ruleset(:forward)
        Retiform.@rule (double, rules) begin
            p(_x)
            =>
            Retiform.@posit q(_x, $(2 * _x))
        end
        Retiform.@rule (ordered, rules) begin
            q(_x, _y > _x)
            r(_z > _y)
            =>
            Retiform.@posit s(_z, _y, _x)
        end
        Retiform.@facts (initial, rules) begin
            p(1)
            p(-3)
            r(1)
            r(5)
        end
        result = Retiform.@inference begin
            Retiform.activate(rules)
            (Retiform.start_inference(), facts(Retiform.active_inference()))
        end
        @test result == (nothing, Set([F(:p, 1), F(:p, -3), F(:r, 1), F(:r, 5),
                                       F(:q, 1, 2), F(:q, -3, -6), F(:s, 5, 2, 1)]))

        # An existential, and retracting the fact that blocks it
        rules = Retiform.Ruleset(:existential)
        Retiform.@rule (unblocked, rules) begin
            item(_x)
            no(blocked(_x))
            =>
            Retiform.@posit ok(_x)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.@posit item(1)
            Retiform.@posit item(2)
            blocker = Retiform.@posit blocked(2)
            Retiform.start_inference()
            @test F(:ok, 1) in facts(inference)
            @test F(:ok, 2) ∉ facts(inference)
            Retiform.retract(blocker)
            Retiform.start_inference()
            @test F(:ok, 2) in facts(inference)
            @test inference.cycle == 2
        end

        # Retracting a fact removes the rule instances that it matched, in any clause
        rules = Retiform.Ruleset(:retraction)
        Retiform.@rule (pair, rules) begin
            a(_x)
            b(_y)
            =>
            Retiform.@posit c(_x, _y)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference()
            agenda() = only(values(inference.agenda))
            a = Retiform.@posit a(1)
            b = Retiform.@posit b(2)
            @test length(agenda()) == 1
            Retiform.retract(b)
            @test isempty(agenda())
            Retiform.@posit b(3)
            @test length(agenda()) == 1
            Retiform.retract(a)
            @test isempty(agenda())
            Retiform.start_inference()
            @test facts(inference) == Set([F(:b, 3)])

            # Retracting a stale assertion of a fact only warns
            Retiform.@posit a(1)
            @test_logs (:warn, r"not found") Retiform.retract(a)
            @test F(:a, 1) in facts(inference)
        end

        # @replace, and asserting a fact again
        Retiform.@inference begin
            a = Retiform.@posit p(1)
            b = Retiform.@replace a p(2)
            @test facts(Retiform.active_inference()) == Set([F(:p, 2)])
            @test b.fact == F(:p, 2)
            @test (@test_logs Retiform.@posit(p(2))) === b
        end

        # true and 1 are different facts, and patterns for them have their own match nodes
        fired = Symbol[]
        rules = Retiform.Ruleset(:bool)
        Retiform.@rule (one, rules) begin
            p(1)
            =>
            push!(fired, :one)
        end
        Retiform.@rule (truth, rules) begin
            p(true)
            =>
            push!(fired, :truth)
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            one = Retiform.@posit p(1)
            @test Retiform.@posit(p(true)) !== one
            @test facts(Retiform.active_inference()) == Set([F(:p, 1), F(:p, true)])
            Retiform.start_inference()
            @test sort(fired) == [:one, :truth]
        end

        # Stopping, and errors in actions
        function run_rule(action)
            rules = Retiform.Ruleset(:stop)
            Retiform.@rule (stop, rules) begin
                go()
                =>
                action()
            end
            Retiform.@inference begin
                Retiform.activate(rules)
                Retiform.@posit go()
                Retiform.start_inference()
            end
        end
        @test run_rule(Retiform.succeed) === true
        @test run_rule(Retiform.fail) === false
        @test run_rule(Retiform.stop_simulation) === nothing
        @test_throws ErrorException("boom") run_rule(() -> error("boom"))
        @test isnothing(Retiform.current_inference)

        # A shared match node feeds every rule that uses it, rules fire in the order they
        # were defined with the :order strategy, and every node has its own id.
        fired = Symbol[]
        rules = Retiform.Ruleset(:order)
        Retiform.@rule (second, rules) begin
            q(_y)
            p(_x)
            =>
            push!(fired, :second)
        end
        Retiform.@rule (first, rules) begin
            p(_x)
            =>
            push!(fired, :first)
        end
        @test [rule.order for rule in rules.rules] == [1, 2]
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.set_inference_strategy!(:order)
            Retiform.activate(rules)
            Retiform.@posit p(1)
            Retiform.@posit q(1)
            Retiform.start_inference()
            @test fired == [:second, :first]
            match_nodes = reduce(vcat, collect(values(inference.match_index)))
            @test length(match_nodes) == 2
            @test sort([node.id for node in match_nodes]) == ["M1", "M2"]
            @test [node.id for node in inference.rule_nodes] == ["R1", "R2"]

            path, io = mktemp()
            close(io)
            Retiform.graph_network(path; title="order")
            dot = read(path, String)
            rm(path)
            @test startswith(dot, "digraph G {")
            @test occursin("R2: first", dot)
        end

        # An edge that more than one rule uses shows how many, from an existential join
        # node as from a binding join node
        shared = Retiform.Ruleset(:shared)
        Retiform.@rule (a, shared) begin
            no(p(__))
            q(_x)
            =>
            nothing
        end
        Retiform.@rule (b, shared) begin
            no(p(__))
            q(_x)
            =>
            nothing
        end
        Retiform.@inference begin
            Retiform.activate(shared)
            dot = mktemp() do path, io
                close(io)
                Retiform.graph_network(path)
                read(path, String)
            end
            id(label) = match(Regex("(node\\d+) \\[(?:shape=\\w+, )?label=\"" *
                                    replace(label, "(" => "\\(", ")" => "\\)") * "\""),
                              dot)[1]
            edge(from, to) = match(Regex(id(from) * " -> " * id(to) * "(.*)"), dot)[1]
            @test edge("J1: join", "J2: join (no)") == " [label = \"2\"]"
            @test edge("J2: join (no)", "J3: join") == " [label = \"2\"]"
            @test edge("J3: join", "R1: a") == ""
        end

        # Defining a rule again replaces it and keeps its position in the ruleset
        Retiform.@rule (second, rules) begin
            p(_x)
            =>
            push!(fired, :second_redefined)
        end
        @test [rule.name for rule in rules.rules] == [:second, :first]
        @test [rule.order for rule in rules.rules] == [1, 2]
        empty!(fired)
        Retiform.@inference begin
            Retiform.set_inference_strategy!(:order)
            Retiform.activate(rules)
            Retiform.@posit p(1)
            Retiform.start_inference()
            @test fired == [:second_redefined, :first]
        end

        # :depth runs the newest rule instance first, and :breadth the oldest, including
        # instances added in the same cycle
        rules = Retiform.Ruleset(:recency)
        Retiform.@rule (x, rules) begin
            p(_x)
            =>
            push!(fired, (:x, _x))
        end
        Retiform.@rule (y, rules) begin
            p(_x)
            q()
            =>
            push!(fired, (:y, _x))
        end
        Retiform.@rule (z, rules) begin
            r()
            =>
            Retiform.@posit p(1)
            Retiform.@posit p(2)
        end
        for (strategy, expected) in ((:depth, [(:y, 2), (:x, 2), (:y, 1), (:x, 1)]),
                                     (:breadth, [(:x, 1), (:y, 1), (:x, 2), (:y, 2)]))
            # Asserted before the inference starts, or by a rule
            for start in ([F(:p, 1), F(:p, 2)], [F(:r)])
                fired = Any[]
                Retiform.@inference begin
                    Retiform.set_inference_strategy!(strategy)
                    Retiform.activate(rules)
                    Retiform.@posit q()
                    foreach(Retiform.assert, start)
                    Retiform.start_inference()
                end
                @test fired == expected
            end
        end

        # Among rule instances with the same sort key, a new one goes after the others, or
        # before them if when_equal is :before. Retracting a fact removes its instances
        # from the middle of the queue.
        rules = Retiform.Ruleset(:ties)
        Retiform.@rule (a, rules) begin
            p(_x)
            =>
            push!(fired, (:a, _x))
        end
        Retiform.@rule (b, rules) begin
            p(_x)
            =>
            push!(fired, (:b, _x))
        end
        for (when_equal, expected) in ((:after, [(:a, 1), (:a, 3), (:b, 1), (:b, 3)]),
                                       (:before, [(:a, 3), (:a, 1), (:b, 3), (:b, 1)]))
            fired = Any[]
            Retiform.@inference begin
                Retiform.set_inference_strategy!(:order, when_equal)
                Retiform.activate(rules)
                Retiform.start_inference()
                Retiform.@posit p(1)
                p_2 = Retiform.@posit p(2)
                Retiform.@posit p(3)
                Retiform.retract(p_2)
                @test length(only(values(Retiform.active_inference().agenda))) == 4
                Retiform.start_inference()
            end
            @test fired == expected
        end

        # :complexity runs the instance of the most specific rule first, and :simplicity the
        # least specific, whichever instance is newer
        rules = Retiform.Ruleset(:specificity)
        Retiform.@rule (general, rules) begin
            p(_x)
            =>
            push!(fired, :general)
        end
        Retiform.@rule (specific, rules) begin
            q(_x > 0)
            r(_y)
            =>
            push!(fired, :specific)
        end
        @test [rule.specificity for rule in rules.rules] == [2, 5]
        for (strategy, expected) in ((:complexity, [:specific, :general]),
                                     (:simplicity, [:general, :specific]))
            for facts in ([F(:p, 1), F(:q, 1), F(:r, 2)], [F(:q, 1), F(:r, 2), F(:p, 1)])
                fired = Any[]
                Retiform.@inference begin
                    Retiform.set_inference_strategy!(strategy)
                    Retiform.activate(rules)
                    foreach(Retiform.assert, facts)
                    Retiform.start_inference()
                end
                @test fired == expected
            end
        end

        # :random runs every instance once, in an order that the random number generator
        # decides
        rules = Retiform.Ruleset(:random)
        Retiform.@rule (each, rules) begin
            p(_x)
            =>
            push!(fired, _x)
        end
        function random_order(seed)
            empty!(fired)
            Random.seed!(seed)
            Retiform.@inference begin
                Retiform.set_inference_strategy!(:random)
                Retiform.activate(rules)
                foreach(x -> Retiform.assert(F(:p, x)), 1:20)
                Retiform.start_inference()
            end
            return copy(fired)
        end
        order = random_order(1)
        @test sort(order) == 1:20
        @test order != 1:20 && order != 20:-1:1
        @test random_order(1) == order
        @test random_order(2) != order

        # A join is indexed by the variables both sides bind. Values in the same set must
        # still be compared: 1 and 1.0 join, but true and 1, which hash alike, do not.
        rules = Retiform.Ruleset(:hashed)
        Retiform.@rule (pair, rules) begin
            p(_x)
            q(_x, _y)
            =>
            push!(fired, (_x, _y))
        end
        fired = Any[]
        Retiform.@inference begin
            Retiform.set_inference_strategy!(:breadth)
            Retiform.activate(rules)
            Retiform.start_inference(iterations=0)
            foreach(Retiform.assert, [F(:q, 1.0, :a), F(:q, true, :b), F(:q, 2, :c)])
            foreach(Retiform.assert, [F(:p, 1), F(:p, true), F(:p, 3)])
            Retiform.assert(F(:q, 1, :d))
            join_node = only(Retiform.active_inference().rule_nodes).join_node
            @test join_node.memory.key_variables == [:_x]
            Retiform.start_inference()
        end
        @test fired == [(1, :a), (true, :b), (1, :d)]

        # When a retraction makes no(...) hold, the left match it passes on does not join
        # with the retracted fact, as the match node that feeds both join nodes removes the
        # fact from both before passing on the removal
        rules = Retiform.Ruleset(:no_then_join)
        Retiform.@rule (never, rules) begin
            p(_x)
            no(b(_x))
            b(_x)
            =>
            push!(fired, _x)
        end
        fired = Any[]
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            @test length(only(values(inference.match_index[:b])).successors) == 2
            Retiform.start_inference(iterations=0)
            Retiform.@posit p(1)
            b_1 = Retiform.@posit b(1)
            seq = inference.next_instance_seq
            Retiform.retract(b_1)
            @test inference.next_instance_seq == seq # no instance, even for a moment
            Retiform.start_inference()
        end
        @test isempty(fired)

        # Quotes and backslashes in labels are escaped
        rules = Retiform.Ruleset(:quotes)
        Retiform.@rule (quoted, rules) begin
            _p = p("al", _x:(_x != "a\\b"))
            q(_y:(_y != "\"" * _x))
            no(r(_z != _y * "\""))
            =>
            nothing
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            path, io = mktemp()
            close(io)
            Retiform.graph_network(path; title="\"Quotes\"")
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
        rules = Retiform.Ruleset(:same)
        Retiform.@rule (same, rules) begin
            p(_x)
            p(_x)
            =>
            push!(fired, _x)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference()
            Retiform.@posit p(1)
            Retiform.@posit p(2)
            @test length(only(values(inference.agenda))) == 2
            Retiform.start_inference()
            @test sort(fired) == [1, 2]
            @test length(only(values(inference.match_index))) == 1
        end

        # A constraint that throws an error, or returns something other than a Bool, is
        # taken to be false. Then the assertion is undone and a ConstraintError thrown.
        rules = Retiform.Ruleset(:errors)
        Retiform.@rule (number, rules) begin
            n(_x)
            =>
            nothing
        end
        Retiform.@rule (third, rules) begin
            n(_x:(_x % 3 == 0))
            =>
            nothing
        end
        Retiform.@rule (unblocked, rules) begin
            n(_x)
            no(blocked(_y > _x))
            =>
            nothing
        end
        Retiform.@rule (truthy, rules) begin
            t(_x:(_x + 1))
            =>
            nothing
        end
        thrown(f) = try f(); nothing catch e e end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference()
            Retiform.@posit n(3)
            agenda() = sort(string.(only(values(inference.agenda))))
            before = agenda()
            @test length(before) == 3
            for (fact, exception) in ((:(n(foo)), MethodError),
                                      (:(blocked(foo)), MethodError),
                                      (:(t(1)), TypeError))
                e = thrown(() -> Retiform.assert(fact.args[1], fact.args[2:end]...))
                @test e isa Retiform.ConstraintError
                @test e.exception isa exception
                @test startswith(sprint(showerror, e),
                                 "ConstraintError: a constraint threw an error while " *
                                 "asserting $fact, so it was not asserted:\n")
                @test facts(inference) == Set([F(:n, 3)])
                @test agenda() == before
                @test isnothing(inference.constraint_error)
            end
            # Matching still works after an error
            Retiform.@posit n(6)
            @test length(agenda()) == 6
        end

        # A constraint that throws while a ruleset is matched against working memory
        # leaves it active, with the constraint taken to be false
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.@posit n(foo)
            e = thrown(() -> Retiform.activate(rules))
            @test e isa Retiform.ConstraintError
            @test e.context == "while activating rule third"
            @test length(inference.rule_nodes) == 4
            Retiform.start_inference()
            @test inference.cycle == 2 # number and unblocked
        end

        # A rule activated after facts are asserted counts only the facts with its
        # pattern's predicate for all(...)
        fired = Any[]
        rules = Retiform.Ruleset(:all_later)
        Retiform.@rule (all_positive, rules) begin
            all(p(_x:(_x > 0)))
            =>
            push!(fired, :all_positive)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.@posit p(1)
            Retiform.@posit other(1)
            Retiform.activate(rules)
            @test only(inference.match_index[:p]).n[] == 1
            Retiform.start_inference()
            @test fired == [:all_positive]
        end

        # any(...) holds while at least one fact joins, and passes on its left match once
        # however many do. notall(...) holds while at least one fact with the pattern's
        # predicate does not match or does not join.
        rules = Retiform.Ruleset(:any_notall)
        Retiform.@rule (some_q, rules) begin
            p(_x)
            any(q(_x, _))
            =>
            nothing
        end
        Retiform.@rule (not_all_bigger, rules) begin
            p(_x)
            notall(q(_, _y:(_y > _x)))
            =>
            nothing
        end
        Retiform.@rule (not_all_positive, rules) begin
            p(_)
            notall(q(_, _y > 0))
            =>
            nothing
        end
        rule_names(inference) = sort([instance.rule.name
                                      for queue in values(inference.agenda)
                                      for instance in queue])
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference(iterations=0)
            Retiform.@posit p(1)
            # With no q facts, any(...) and notall(...) do not hold
            @test rule_names(inference) == []
            q_1 = Retiform.@posit q(1, 5)
            @test rule_names(inference) == [:some_q]
            q_2 = Retiform.@posit q(1, 6)
            @test rule_names(inference) == [:some_q]
            # q(2, 0) does not join with p(1) for some_q, does not join for
            # not_all_bigger, and does not match for not_all_positive
            q_3 = Retiform.@posit q(2, 0)
            @test rule_names(inference) == [:not_all_bigger, :not_all_positive, :some_q]
            Retiform.retract(q_3)
            @test rule_names(inference) == [:some_q]
            Retiform.retract(q_1)
            @test rule_names(inference) == [:some_q]
            Retiform.retract(q_2)
            @test rule_names(inference) == []
        end
        # The same, for a ruleset activated after the facts are asserted
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.start_inference(iterations=0)
            Retiform.@posit p(1)
            Retiform.@posit q(1, 5)
            Retiform.@posit q(2, 0)
            Retiform.activate(rules)
            @test rule_names(inference) == [:not_all_bigger, :not_all_positive, :some_q]
        end

        # no(...) and notany(...) of the same pattern share a join node
        rules = Retiform.Ruleset(:no_notany)
        Retiform.@rule (with_no, rules) begin
            p(_x)
            no(q(_x))
            =>
            nothing
        end
        Retiform.@rule (with_notany, rules) begin
            p(_x)
            notany(q(_x))
            =>
            nothing
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            join_nodes = [node.join_node for node in Retiform.active_inference().rule_nodes]
            @test length(join_nodes) == 2 && join_nodes[1] === join_nodes[2]
            @test join_nodes[1].existential === :no
        end

        # Activating a ruleset again only activates the rules added to it since, and
        # asserts its initial facts again
        fired = Any[]
        rules = Retiform.Ruleset(:again)
        Retiform.@rule (first, rules) begin
            n(_x)
            =>
            push!(fired, (:first, _x))
        end
        Retiform.@facts (initial, rules) begin
            n(1)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.activate(rules)
            @test length(inference.rule_nodes) == 1
            Retiform.start_inference()
            @test fired == [(:first, 1)]
            Retiform.retract(only(values(inference.working_memory)))
            Retiform.@rule (second, rules) begin
                n(_x)
                =>
                push!(fired, (:second, _x))
            end
            Retiform.activate(rules)
            @test [node.rule.name for node in inference.rule_nodes] == [:first, :second]
            Retiform.start_inference()
            @test fired[2:end] == [(:second, 1), (:first, 1)]
        end

        # Undoing a failed assertion puts the agenda back as it was: rule instances keep
        # their places, and a rule that has already run is not added again
        fired = Any[]
        rules = Retiform.Ruleset(:undo)
        Retiform.@rule (unblocked, rules) begin
            n(_x)
            no(blocked(_))
            =>
            push!(fired, _x)
        end
        Retiform.@rule (even, rules) begin
            blocked(_y:(_y % 2 == 0))
            =>
            nothing
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference()
            Retiform.@posit n(1)
            Retiform.start_inference()
            @test fired == [1]
            Retiform.@posit n(2)
            Retiform.@posit n(3)
            agenda() = string.(only(values(inference.agenda)))
            before = agenda()
            @test length(before) == 2
            matches = Set(first(inference.rule_nodes).matches)
            seq = inference.next_instance_seq
            # blocked(foo) blocks every instance, then even's constraint throws
            @test_throws Retiform.ConstraintError Retiform.@posit blocked(foo)
            @test agenda() == before
            @test Set(first(inference.rule_nodes).matches) == matches # in any order
            @test inference.next_instance_seq == seq
            @test isnothing(inference.agenda_log)
            Retiform.start_inference()
            @test fired == [1, 3, 2]
        end

        # Rules whose constraints are written the same way, but use different values, do
        # not share a match node
        fired = Any[]
        rules = Retiform.Ruleset(:limits)
        let limit = 3
            Retiform.@rule (above_3, rules) begin
                p(_x > limit)
                =>
                push!(fired, (limit, _x))
            end
        end
        let limit = 100
            Retiform.@rule (above_100, rules) begin
                p(_x > limit)
                =>
                push!(fired, (limit, _x))
            end
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            Retiform.@posit p(5)
            Retiform.start_inference()
            @test fired == [(3, 5)]
            @test length(only(values(Retiform.active_inference().match_index))) == 2
        end

        # A ruleset sees the facts that were asserted before it was activated, including
        # another ruleset's initial facts, and can be activated after the inference starts.
        function double_rules(name)
            rules = Retiform.Ruleset()
            Retiform.@rule (double, rules) begin
                p(_x)
                =>
                Retiform.@posit q(_x, $name)
            end
            Retiform.@rule (start, rules) begin
                =>
                Retiform.@posit started($name)
            end
            Retiform.@rule (none, rules) begin
                no(blocked())
                =>
                Retiform.@posit unblocked($name)
            end
            return rules
        end
        initial = Retiform.Ruleset()
        Retiform.@facts (initial, initial) begin
            p(1)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.@posit p(2)
            Retiform.activate(initial)
            Retiform.activate(double_rules(:before))
            Retiform.start_inference()
            # The second ruleset shares the first one's match and join nodes for p(_x)
            Retiform.activate(double_rules(:after))
            Retiform.@posit p(3)
            Retiform.start_inference()
            @test facts(inference) ==
                  Set([F(:p, 1), F(:p, 2), F(:p, 3),
                       F(:started, :before), F(:started, :after),
                       F(:unblocked, :before), F(:unblocked, :after),
                       (F(:q, i, name) for i in 1:3, name in (:before, :after))...])
        end

        # The name nothing means the value nothing in patterns, @facts, and @posit, and
        # does not match the symbol :nothing
        rules = Retiform.Ruleset(:nothing)
        Retiform.@facts (initial, rules) begin
            p(1, nothing)
            p(2, _)
            p(3, value)
        end
        Retiform.@rule (empty, rules) begin
            p(_x, nothing)
            =>
            Retiform.@posit empty(_x, nothing)
        end
        @test rules.rules[1].preconditions[1].match_pattern == Pattern(:p, (:_x, nothing))
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.@posit p(4, nothing)
            Retiform.assert(F(:p, 5, :nothing))
            Retiform.start_inference()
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
        rules = Retiform.Ruleset(:fields)
        Retiform.@rule (adult, rules) begin
            _p = person(name=_n, age=_a >= 18)
            =>
            Retiform.@posit adult(_n, $(_p[:age]))
        end
        Retiform.@rule (minor, rules) begin
            person(age=_a < 18, name=_n)
            parent(_x, _n)
            person(name=_x, city=_c)
            =>
            Retiform.@posit lives(name=_n, city=_c)
        end
        Retiform.@rule (no_city, rules) begin
            person(name=_n)
            no(person(name=_n, city=_))
            =>
            Retiform.@posit homeless(_n)
        end
        Retiform.@facts (initial, rules) begin
            person(name=bob, age=42, city="Leeds")
            person(name=al, age=17)
            parent(bob, al)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference()
            @test facts(inference) == Set([person(name=:bob, age=42, city="Leeds"),
                                           person(name=:al, age=17),
                                           Fact(:parent, (:bob, :al)),
                                           Fact(:adult, (:bob, 42)),
                                           Fact(:lives, (name=:al, city="Leeds")),
                                           Fact(:homeless, (:al,))])

            # Asserting the same fact with its fields in another order finds the first.
            n_facts = length(inference.working_memory)
            a = Retiform.@posit person(age=17, name=al)
            @test a.fact == person(name=:al, age=17)
            @test a in values(inference.working_memory)
            @test length(inference.working_memory) == n_facts

            # A field set to nothing is still a field, which no(...) sees.
            n = 20
            tim = Retiform.@posit person(name=tim, age=$(n + 1), city=nothing)
            Retiform.start_inference()
            @test Fact(:adult, (:tim, 21)) in facts(inference)
            @test Fact(:homeless, (:tim,)) ∉ facts(inference)

            # Replacing a fact matches its new fields, and retraction unmatches it.
            tim = Retiform.@replace tim person(name=tim, age=$n)
            @test tim.fact == person(name=:tim, age=20)
            Retiform.start_inference()
            @test Fact(:homeless, (:tim,)) in facts(inference)
            Retiform.retract(tim)
            @test person(name=:tim, age=20) ∉ facts(inference)
            @test Retiform.assert(:person; name=:sue, age=30).fact ==
                  person(name=:sue, age=30)
            @test_throws ArgumentError Retiform.assert(:person, :sue; age=30)
        end

        # Patterns that differ only in the order of their fields share a match node.
        rules = Retiform.Ruleset(:sharing)
        Retiform.@rule (one, rules) begin
            person(name=_n, age=_a)
            =>
            nothing
        end
        Retiform.@rule (two, rules) begin
            person(age=_a, name=_n)
            =>
            nothing
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            @test length(inference.match_index[:person]) == 1
        end

        # A rule can modify the fact it matched, which matches it again.
        rules = Retiform.Ruleset(:modify)
        Retiform.@rule (birthday, rules) begin
            _p = person(name=_n, age=_a < 3)
            =>
            Retiform.@modify _p age=$(_a + 1)
        end
        Retiform.@facts (initial, rules) begin
            person(name=bob, age=0, city="Leeds")
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference()
            @test facts(inference) == Set([person(name=:bob, age=3, city="Leeds")])
            @test inference.cycle == 3
        end

        Retiform.@inference begin
            inference = Retiform.active_inference()
            bob = Retiform.@posit person(name=bob, age=42, city="Leeds")

            # Fields can be separated by spaces, by commas, or follow a semicolon, and
            # are changed or added. Their values are written as for @posit.
            city = "York"
            bob = Retiform.@modify bob age=43 city=$city
            @test bob.fact == person(name=:bob, age=43, city="York")
            bob = Retiform.@modify(bob, job=cook, city=_)
            @test bob.fact == person(name=:bob, age=43, city=nothing, job=:cook)
            _a = 50
            bob = Retiform.@modify(bob; age=_a, spouse=nothing)
            @test bob.fact == person(name=:bob, age=50, city=nothing, job=:cook,
                                     spouse=nothing)
            @test facts(inference) == Set([bob.fact])

            # Modifying a fact into one that is already asserted returns that assertion.
            al = Retiform.@posit person(name=al, age=17)
            @test Retiform.@modify(bob, name=al, age=17, city=_, job=_, spouse=_).fact ==
                  person(name=:al, age=17, city=nothing, job=nothing, spouse=nothing)
            sue = Retiform.@posit person(name=sue, age=17)
            @test Retiform.@modify(sue, name=al) === al
            @test facts(inference) == Set([al.fact, person(name=:al, age=17, city=nothing,
                                                           job=nothing, spouse=nothing)])

            # A fact with positional arguments can't be modified, nor can a field be given
            # a value that is not allowed, and the assertion is left in working memory.
            parent = Retiform.@posit parent(bob, al)
            @test_throws ArgumentError Retiform.@modify parent age=1
            @test_throws ArgumentError Retiform.modify(al; _x=1)
            @test_throws ArgumentError Retiform.modify(al; age=[1])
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
        for expr in (:(Retiform.@modify _p), :(Retiform.@modify _p 43),
                     :(Retiform.@modify _p age), :(Retiform.@modify(_p, age=1, age=2)),
                     :(Retiform.@modify _p f(x)=1), :(Retiform.@modify(_p; age)))
            @test expansion_error(expr) isa ArgumentError
        end
    end

    @testset "Backward chaining" begin
        # The rules of examples/Simple_Goal_Test.jl, with a forward rule that wants to know
        # who is in a bad mood
        function simple_goal_rules(seen)
            rules = Retiform.Ruleset(:simple_goal)
            Retiform.@rule (rule_1, rules) begin
                overworked(_name)
                <=
                lecturing(_name)
                marking_practicals(_name)
            end
            Retiform.@rule (rule_2, rules) begin
                lecturing(alison)
                <=
                month(february)
            end
            Retiform.@rule (rule_3, rules) begin
                marking_practicals(_name)
                <=
                month(february)
            end
            Retiform.@rule (rule_4, rules) begin
                bad_mood(_name)
                <=
                overworked(_name)
            end
            Retiform.@rule (rule_5, rules) begin
                bad_mood(_name)
                <=
                slept_badly(_name)
            end
            Retiform.@rule (wants_bad_mood, rules) begin
                bad_mood(_who)
                =>
                push!(seen, _who)
            end
            Retiform.@facts (initial, rules) begin
                month(february)
                year(2023)
            end
            return rules
        end
        # The output of f, with the inference's trace on
        function traced(f)
            mktemp() do path, io
                redirect_stdout(io) do
                    Retiform.active_inference().trace = true
                    f()
                    Retiform.active_inference().trace = false
                end
                close(io)
                read(path, String)
            end
        end
        canonical(goals) = Set(string(goal) for goal in keys(goals))

        # A forward rule that needs bad_mood(_who) posts it as a goal when the inference
        # starts, and the backward rules post their subgoals in turn. month has no backward
        # rule, so it is never a goal.
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(simple_goal_rules(Any[]))
            output = traced(() -> Retiform.start_inference(iterations=0))
            @test contains(output, "+++ g-1: bad_mood(_who)")
            @test canonical(inference.goals) ==
                  Set(["bad_mood(_g1)", "overworked(_g1)", "lecturing(_g1)"])
            # The same goal with other variable names is not posted again
            Retiform.post_goal!(Pattern(:bad_mood, (:_someone,)))
            Retiform.send_goals!(inference)
            @test length(inference.goals) == 3
            # Goals are held as goals, with negative sequence numbers
            @test all(goal isa Retiform.Goal && goal.seq < 0 for goal in values(inference.goals))
            # A goal is not a fact, so it can't be retracted
            @test_throws MethodError Retiform.retract(first(values(inference.goals)))
        end

        # Recursive rules post each goal once, so posting ends, even for a cycle of parents
        rules = Retiform.Ruleset(:ancestors)
        Retiform.@rule (parent_is_ancestor, rules) begin
            ancestor(_x, _y)
            <=
            parent(_x, _y)
        end
        Retiform.@rule (grandparent_is_ancestor, rules) begin
            ancestor(_x, _z)
            <=
            parent(_x, _y)
            ancestor(_y, _z)
        end
        Retiform.@rule (wants_ancestors, rules) begin
            ancestor(a, _z)
            =>
            nothing
        end
        Retiform.@facts (initial, rules) begin
            parent(a, b)
            parent(b, c)
            parent(c, a)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference(iterations=0)
            @test canonical(inference.goals) ==
                  Set(["ancestor(a, _g1)", "ancestor(b, _g1)", "ancestor(c, _g1)"])
        end

        # A goal posted while asserting a fact that fails is dropped with it
        rules = Retiform.Ruleset(:failing)
        Retiform.@rule (wants_g, rules) begin
            n(_x)
            g(_x)
            =>
            nothing
        end
        Retiform.@rule (throws, rules) begin
            n(_x:(_x > 0))
            =>
            nothing
        end
        Retiform.@rule (proves_g, rules) begin
            g(_x)
            <=
            m(_x)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference(iterations=0)
            @test_throws Retiform.ConstraintError Retiform.assert(Fact(:n, (:foo,)))
            @test isempty(inference.goals) && isempty(inference.pending_goals)
            Retiform.assert(Fact(:n, (1,)))
            @test canonical(inference.goals) == Set(["g(1)"])
        end

        # Running the inference proves what the forward rule needs, and asserts every fact
        # proved on the way. Backward rule instances go on their own agenda.
        seen = Any[]
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(simple_goal_rules(seen))
            Retiform.start_inference()
            @test seen == [:alison]
            facts = Set(assertion.fact for assertion in values(inference.working_memory))
            @test issubset(Set([Retiform.Fact(:overworked, (:alison,)), Retiform.Fact(:lecturing, (:alison,)),
                                Retiform.Fact(:marking_practicals, (:alison,)), Retiform.Fact(:bad_mood, (:alison,))]),
                           facts)
            @test all(isempty, values(inference.backward_agenda)) && !inference.running
        end

        # Backward rule instances run before any forward one, whatever its priority and the
        # strategy, so a forward rule never acts on a fact that is about to be proved
        for strategy in (:depth, :breadth, :order, :random, :complexity, :simplicity)
            fired = Any[]
            rules = simple_goal_rules(Any[])
            Retiform.@rule (not_in_bad_mood, rules, priority = 10) begin
                person(_x)
                no(bad_mood(_x))
                =>
                push!(fired, _x)
            end
            Retiform.@facts (people, rules) begin
                person(alison)
                person(bob)
            end
            Retiform.@inference begin
                Retiform.set_inference_strategy!(strategy)
                Retiform.activate(rules)
                Retiform.start_inference()
            end
            @test fired == [:bob]
        end

        # A backward rule's action runs after its fact is asserted
        log = Any[]
        rules = Retiform.Ruleset(:action)
        Retiform.@rule (proves_g, rules) begin
            g(_x)
            <=
            m(_x)
            =>
            push!(log, (_x, haskey(Retiform.active_inference().assertion_index,
                                   Retiform.Fact(:g, (_x,)))))
        end
        Retiform.@rule (wants_g, rules) begin
            g(_x)
            =>
            nothing
        end
        Retiform.@facts (initial, rules) begin
            m(1)
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            Retiform.start_inference()
        end
        @test log == [(1, true)]

        # A backward rule whose goal keeps an unbound variable proves nothing
        rules = Retiform.Ruleset(:unbound)
        Retiform.@rule (rule_3, rules) begin
            marking_practicals(_name)
            <=
            month(february)
        end
        Retiform.@rule (wants_marking, rules) begin
            marking_practicals(_who)
            =>
            nothing
        end
        Retiform.@facts (initial, rules) begin
            month(february)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            output = traced(() -> Retiform.start_inference())
            @test contains(output, "--- skip rule_3(0:")
            @test contains(output, "_name is unbound")
            @test !any(a.fact.predicate === :marking_practicals
                       for a in values(inference.working_memory))
        end

        # @check proves a goal and returns the bindings of each distinct answer
        bind(pairs...) = foldl((b, (v, x)) -> Retiform.extend(b, v, x), pairs;
                               init=Retiform.null_bindings)
        function check_rules()
            rules = simple_goal_rules(Any[])
            Retiform.@rule (rule_6, rules) begin
                weather(cold)
                <=
                month(february)
            end
            Retiform.@rule (rule_7, rules) begin
                economy(bad)
                <=
                year(2023)
            end
            return rules
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(check_rules())
            # It works before the inference has started, and asking again gives the same
            @test Retiform.@check(bad_mood(alison)) == [Retiform.null_bindings]
            @test Retiform.@check(bad_mood(alison)) == [Retiform.null_bindings]
            @test Retiform.@check(bad_mood(_who)) == [bind(:_who => :alison)]
            @test Retiform.@check(bad_mood(bob)) == Retiform.Bindings[]
            @test Retiform.@check(weather(cold)) == [Retiform.null_bindings]
            @test Retiform.@check(economy(bad)) == [Retiform.null_bindings]
            @test !inference.running
            # Goals last: a fact asserted later still proves the goal
            Retiform.@posit slept_badly(bob)
            Retiform.start_inference()
            @test haskey(inference.assertion_index, Retiform.Fact(:bad_mood, (:bob,)))
            @test Retiform.check(Pattern(:bad_mood, (:_who,))) ==
                  [bind(:_who => :alison), bind(:_who => :bob)]
        end

        # @check can't be used inside a rule action
        rules = Retiform.Ruleset(:inside)
        Retiform.@rule (checks, rules) begin
            m(_x)
            =>
            Retiform.@check g(1)
        end
        Retiform.@facts (initial, rules) begin
            m(1)
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            @test_throws ArgumentError("@check can't be used inside a rule action") Retiform.start_inference()
        end

        # A recursive query ends, with each ancestor once
        rules = Retiform.Ruleset(:ancestry)
        Retiform.@rule (mother, rules) begin
            ancestor(_x, _m)
            <=
            parents(_x, _m, _)
        end
        Retiform.@rule (father, rules) begin
            ancestor(_x, _f)
            <=
            parents(_x, _, _f)
        end
        Retiform.@rule (mothers_ancestor, rules) begin
            ancestor(_x, _a)
            <=
            parents(_x, _m, _)
            ancestor(_m, _a)
        end
        Retiform.@rule (fathers_ancestor, rules) begin
            ancestor(_x, _a)
            <=
            parents(_x, _, _f)
            ancestor(_f, _a)
        end
        Retiform.@facts (initial, rules) begin
            parents(jeremy, jenny, steven)
            parents(steven, loree, john)
            parents(loree, mary, jason)
            parents(jason, loree, john)
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            answers = Retiform.@check ancestor(steven, _a)
            @test allunique(answers)
            @test Set(answers) == Set(bind(:_a => a) for a in (:loree, :john, :mary, :jason))
        end

        # A proved fact that is retracted is proved again when asked
        rules = Retiform.Ruleset(:reprove)
        Retiform.@rule (proves_g, rules) begin
            g(_x)
            <=
            m(_x)
        end
        Retiform.@facts (initial, rules) begin
            m(a)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            @test Retiform.@check(g(a)) == [Retiform.null_bindings]
            Retiform.retract(inference.assertion_index[Retiform.Fact(:g, (:a,))])
            @test Retiform.@check(g(a)) == [Retiform.null_bindings]
        end

        # A repeated variable only matches equal arguments
        rules = Retiform.Ruleset(:repeated)
        Retiform.@facts (initial, rules) begin
            p(1, 1)
            p(1, 2)
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            @test Retiform.@check(p(_x, _x)) == [bind(:_x => 1)]
        end

        # A query by fields, for facts made from a template
        rules = Retiform.Ruleset(:fields)
        Retiform.@template rules person(name, age=0)
        Retiform.@facts (initial, rules) begin
            person(name=bob)
            person(name=al, age=3)
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            @test Retiform.@check(person(name=_n)) == [bind(:_n => :bob), bind(:_n => :al)]
        end

        # A query is a plain pattern
        function check_error(expr)
            try
                macroexpand(@__MODULE__, expr)
            catch e
                while e isa LoadError
                    e = e.error
                end
                return e
            end
            return nothing
        end
        @test check_error(:(Retiform.@check p(_x > 1))) isa ArgumentError
        @test check_error(:(Retiform.@check no(p(_x)))) isa ArgumentError
        @test check_error(:(Retiform.@check _f = p(_x))) isa ArgumentError

        # A retracted proved fact stays retracted until something wants it again, so a
        # forward rule that consumes it runs once rather than forever
        consumed = Ref(0)
        rules = Retiform.Ruleset(:consume)
        Retiform.@rule (proves_g, rules) begin
            g(_x)
            <=
            p(_x)
        end
        Retiform.@rule (consume, rules) begin
            _f = g(_x)
            =>
            consumed[] += 1
            Retiform.retract(_f)
        end
        Retiform.@facts (initial, rules) begin
            p(1)
        end
        Retiform.@inference begin
            Retiform.activate(rules)
            Retiform.start_inference(iterations=50)
            @test consumed[] == 1
        end

        # Modifying a proved fact doesn't bring the old fact back
        cheered = Ref(0)
        rules = Retiform.Ruleset(:modify)
        Retiform.@template rules status(name, mood)
        Retiform.@rule (bad_mood, rules) begin
            status(name=_n, mood=bad)
            <=
            tired(_n)
        end
        Retiform.@rule (cheer_up, rules) begin
            _s = status(name=_n, mood=bad)
            =>
            cheered[] += 1
            Retiform.@modify _s mood=good
        end
        Retiform.@facts (initial, rules) begin
            tired(al)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference(iterations=50)
            moods = [a.fact.arguments.mood for a in values(inference.working_memory)
                     if a.fact.predicate === :status]
            @test moods == [:good]
            @test cheered[] == 1
        end

        # A retracted proved fact is proved again when a rule wants it again
        wanted = Any[]
        rules = Retiform.Ruleset(:again)
        Retiform.@rule (proves_g, rules) begin
            g(_x)
            <=
            p(_x)
        end
        Retiform.@rule (wants_g, rules) begin
            w(_x)
            g(_x)
            =>
            push!(wanted, _x)
        end
        Retiform.@facts (initial, rules) begin
            p(1)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            w = Retiform.@posit w(1)
            Retiform.start_inference()
            Retiform.retract(inference.assertion_index[Retiform.Fact(:g, (1,))])
            Retiform.retract(w)
            Retiform.start_inference()
            @test wanted == [1]
            Retiform.@posit w(1)
            Retiform.start_inference()
            @test wanted == [1, 1]
        end

        # A backward rule's action that stops the inference ends the query, which returns
        # the answers so far
        rules = Retiform.Ruleset(:stops)
        Retiform.@rule (proves_g, rules) begin
            g(_x)
            <=
            p(_x)
            =>
            Retiform.succeed()
        end
        Retiform.@facts (initial, rules) begin
            p(1)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            @test Retiform.@check(g(_x)) == [bind(:_x => 1)]
            @test !inference.running
        end

        # null_bindings is exported, to compare with the answer to a query without variables
        @test :null_bindings in names(Retiform)
        @test null_bindings == Retiform.Bindings()

        # A query is checked against the predicate's template
        rules = Retiform.Ruleset(:query_template)
        Retiform.@template rules person(name, age=0)
        Retiform.@inference begin
            Retiform.activate(rules)
            @test_throws ArgumentError Retiform.@check person(bob, 0)
            @test_throws ArgumentError Retiform.@check person(nam=_n)
        end
    end

    @testset "Templates" begin
        facts(inference) = Set(assertion.fact for assertion in values(inference.working_memory))
        person(; fields...) = Fact(:person, values(fields))
        Template = Retiform.Template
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
        apply(fact) = Retiform.apply_template(t, fact)
        @test apply(person(name=:bob, age=42)) == person(name=:bob, age=42, city=nothing)
        @test apply(person(name=:bob, age=42, city="Leeds")) ==
              person(name=:bob, age=42, city="Leeds")
        @test apply(person(age=42, name=:bob, city=1)) === person(age=42, name=:bob, city=1)
        @test_throws ArgumentError apply(person(name=:bob))
        @test_throws ArgumentError apply(person(name=:bob, age=42, job=:cook))
        @test_throws ArgumentError apply(Fact(:person, (:bob, 42)))
        @test_throws ArgumentError apply(Fact(:person, ()))
        all_defaults = Template(:config, (:debug, :level), (debug=false, level=1))
        @test Retiform.apply_template(all_defaults, Fact(:config, ())) ==
              Fact(:config, (debug=false, level=1))

        # @template parses fields and defaults, which are constants as in @facts.
        rules = Retiform.Ruleset(:templates)
        Retiform.@template rules person(name, age=0, city=_, spouse=nothing, job=cook,
                                          alive=true, height=-1.5, note="none")
        template = rules.templates[:person]
        @test template.fields == (:name, :age, :city, :spouse, :job, :alive, :height, :note)
        @test template.defaults == (age=0, alive=true, city=nothing, height=-1.5, job=:cook,
                                    note="none", spouse=nothing)
        Retiform.@template rules person(; name, age=0)
        @test rules.templates[:person] == Template(:person, (:name, :age), (age=0,))
        @test length(rules.templates) == 1
        for clause in (:person, :(person()), :(person(;)), :(person(1)), :(person(name, name)),
                       :(person(_x)), :(person(_)), :(person(name, age=_x)),
                       :(person(name, age=1 + 1)), :(person(name, age=:bob)),
                       :(_x(name)), :(person(name, f(x)=1)), :(person(name, age=[1])))
            @test expansion_error(:(Retiform.@template rules $clause)) isa ArgumentError
        end

        # Activating a ruleset checks its templates against its rules, its initial facts,
        # working memory, and other rulesets, and changes nothing if they don't fit.
        function activate_error(setup, rules)
            Retiform.@inference begin
                inference = Retiform.active_inference()
                setup(inference)
                n_facts = length(inference.working_memory)
                n_rules = length(inference.rule_nodes)
                templates = copy(inference.templates)
                error = try
                    Retiform.activate(rules)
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
        template_rules() = let rules = Retiform.Ruleset()
            Retiform.@template rules person(name, age, city=nothing)
            rules
        end

        rules = template_rules()
        Retiform.@rule (typo, rules) begin
            person(nmae=_n)
            =>
            nothing
        end
        @test occursin("typo", activate_error(none, rules).msg)

        rules = template_rules()
        Retiform.@rule (positional, rules) begin
            person(_n, _a)
            =>
            nothing
        end
        @test activate_error(none, rules) isa ArgumentError

        rules = template_rules()
        Retiform.@facts (initial, rules) begin
            person(name=bob)
        end
        @test activate_error(none, rules) isa ArgumentError

        # A rule already active must fit a new template too.
        other = Retiform.Ruleset()
        Retiform.@rule (job, other) begin
            person(name=_n, job=_j)
            =>
            nothing
        end
        @test activate_error(_ -> Retiform.activate(other), template_rules()) isa
              ArgumentError

        # Facts already in working memory must have every field of a new template.
        @test activate_error(_ -> Retiform.@posit(person(name=bob, age=42)),
                             template_rules()) isa ArgumentError
        @test activate_error(_ -> Retiform.@posit(person(bob, 42)), template_rules()) isa
              ArgumentError
        @test activate_error(_ -> Retiform.@posit(person(name=bob, age=42, city=nothing)),
                             template_rules()) === nothing

        # Another ruleset's template for the predicate must be the same.
        different = Retiform.Ruleset()
        Retiform.@template different person(name, age)
        @test activate_error(_ -> Retiform.activate(different), template_rules()) isa
              ArgumentError
        @test activate_error(_ -> Retiform.activate(template_rules()),
                             template_rules()) === nothing

        # Once activated, the template fills in defaults and checks asserted facts.
        rules = template_rules()
        Retiform.@rule (homeless, rules) begin
            person(name=_n, city=nothing)
            =>
            Retiform.@posit homeless(_n)
        end
        Retiform.@facts (initial, rules) begin
            person(name=bob, age=42, city="Leeds")
            person(name=al, age=17)
        end
        Retiform.@inference begin
            inference = Retiform.active_inference()
            Retiform.activate(rules)
            Retiform.start_inference()
            al = person(name=:al, age=17, city=nothing)
            @test facts(inference) == Set([person(name=:bob, age=42, city="Leeds"), al,
                                           Fact(:homeless, (:al,))])
            # A fact is the same with or without its defaults.
            @test Retiform.@posit(person(name=al, age=17)).fact == al
            @test Retiform.@posit(person(name=al, age=17, city=nothing)).fact == al
            @test length(inference.working_memory) == 3
            @test Retiform.assert(:person; name=:sue, age=30).fact ==
                  person(name=:sue, age=30, city=nothing)

            sue = Retiform.@posit person(name=sue, age=30)
            n_facts = length(inference.working_memory)
            for expr in (:(Retiform.@posit person(name=tim)),
                         :(Retiform.@posit person(name=tim, age=1, job=cook)),
                         :(Retiform.@posit person(tim, 1)),
                         :(Retiform.@posit person()))
                @test_throws ArgumentError eval(expr)
            end
            # @modify and @replace check the new fact first, and keep the assertion.
            @test_throws ArgumentError Retiform.@modify sue job=cook
            @test_throws ArgumentError Retiform.@replace sue person(name=sue)
            @test_throws ArgumentError Retiform.@replace sue person(name=$(:_x), age=1)
            @test_throws ArgumentError Retiform.@replace sue person(name=sue, age=[1])
            @test sue in values(inference.working_memory)
            @test length(inference.working_memory) == n_facts
            sue = Retiform.@modify sue city="York"
            @test sue.fact == person(name=:sue, age=30, city="York")
            sue = Retiform.@replace sue person(name=sue, age=31)
            @test sue.fact == person(name=:sue, age=31, city=nothing)
        end
    end

    @testset "Classes" begin
        facts(inference) = Set(assertion.fact for assertion in values(inference.working_memory))
        bind(pairs...) = foldl((b, (v, x)) -> Retiform.extend(b, v, x), pairs;
                               init=Retiform.null_bindings)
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
        # The family of ontology.md: mother and father are parents, and parents ancestors
        function family_rules()
            rules = Ruleset(:family)
            @class rules ancestor ()
            @class rules parent (ancestor)
            @class rules mother (parent)
            @class rules father (parent)
            @rule (find_ancestor, rules) begin
                ancestor(_parent, _ancestor)
                parent(_name, _parent)
                =>
                @posit ancestor(_name, _ancestor)
            end
            return rules
        end

        # @class records the direct superclasses, and its declarations add up
        rules = Ruleset()
        @class rules ancestor ()
        @class rules parent (ancestor)
        @class rules person (being, agent)
        @class rules person (agent, named)
        @test rules.classes == Dict(:ancestor => Symbol[],
                                    :parent => [:ancestor],
                                    :person => [:being, :agent, :named])
        @test collect(keys(rules.classes)) == [:ancestor, :parent, :person]
        # A class or superclass must be a name, and a class isn't its own superclass
        for expr in (:(@class rules _x (a)), :(@class rules p (_)), :(@class rules p (_y)),
                     :(@class rules p (p)), :(@class rules p (a, p)), :(@class rules p(a)),
                     :(@class rules p (1)), :(@class rules p (a, 1)), :(@class rules p))
            @test expansion_error(expr) isa ArgumentError
        end

        # Activating merges the classes of the rulesets, which are closed transitively,
        # each superclass once through a diamond. A cycle changes nothing.
        @inference begin
            inference = active_inference()
            a = Ruleset()
            @class a father (parent, male)
            b = Ruleset()
            @class b parent (ancestor)
            @class b male (ancestor)
            activate(a)
            activate(b)
            @test Retiform.predicate_ancestors(inference, :father) ==
                  [:father, :parent, :male, :ancestor]
            @test Retiform.predicate_descendants(inference, :ancestor) ==
                  [:ancestor, :parent, :male, :father]
            @test Retiform.predicate_ancestors(inference, :other) == (:other,)
            @test Retiform.predicate_descendants(inference, :father) == (:father,)
            @test Retiform.is_subclass(inference, :father, :ancestor)
            @test Retiform.is_subclass(inference, :father, :father)
            @test !Retiform.is_subclass(inference, :ancestor, :father)
            classes = deepcopy(inference.classes)
            cycle = Ruleset()
            @class cycle ancestor (person)
            @class cycle person (father)
            @test_throws ArgumentError activate(cycle)
            @test inference.classes == classes
            @test !Retiform.is_subclass(inference, :ancestor, :person)
        end

        # The example of ontology.md: a father and a mother fact match both patterns
        @inference begin
            inference = active_inference()
            activate(family_rules())
            @posit father(doug, milton)
            @posit mother(milton, margaret)
            start_inference()
            @test facts(inference) == Set([Fact(:father, (:doug, :milton)),
                                           Fact(:mother, (:milton, :margaret)),
                                           Fact(:ancestor, (:doug, :margaret))])
            # @check finds the facts of the subclasses too
            @test @check(parent(doug, _p)) == [bind(:_p => :milton)]
            @test Set(@check(ancestor(doug, _a))) ==
                  Set([bind(:_a => :milton), bind(:_a => :margaret)])
            @test @check(father(_c, margaret)) == Retiform.Bindings[]
        end
        # Retracting a fact withdraws what it matched through its class
        @inference begin
            inference = active_inference()
            activate(family_rules())
            father = @posit father(doug, milton)
            @posit mother(milton, margaret)
            parent_node = only(inference.match_index[:parent])
            @test length(parent_node.matches) == 2
            retract(father)
            @test length(parent_node.matches) == 1
            @test all(node -> node.n[] == length(node.matches),
                      Iterators.flatten(values(inference.match_index)))
            start_inference()
            @test Fact(:ancestor, (:doug, :margaret)) ∉ facts(inference)
        end
        # Facts already in working memory match the rules activated with the classes
        @inference begin
            @posit father(doug, milton)
            @posit mother(milton, margaret)
            activate(family_rules())
            start_inference()
            @test Fact(:ancestor, (:doug, :margaret)) in facts(active_inference())
        end

        # Existentials over a superclass count the facts of its subclasses. A fact
        # matches a superclass pattern only if it has the pattern's arity or fields, and
        # through a diamond it matches once.
        function matching_rules(seen)
            rules = Ruleset()
            @class rules father (parent, male)
            @class rules parent (ancestor)
            @class rules male (ancestor)
            @class rules boss (person)
            @rule (orphan, rules) begin
                person(_x)
                no(parent(_x, _))
                =>
                push!(seen, (:orphan, _x))
            end
            @rule (ancestors, rules) begin
                ancestor(_x, _y)
                =>
                push!(seen, (:ancestor, _x, _y))
            end
            @rule (named, rules) begin
                person(name=_n)
                =>
                push!(seen, (:named, _n))
            end
            return rules
        end
        @inference begin
            seen = []
            activate(matching_rules(seen))
            @posit person(doug)
            @posit person(milton)
            @posit father(doug, milton)
            @posit father(doug, milton, extra)
            @posit boss(name=ann, dept=sales)
            @posit boss(dept=sales)
            start_inference()
            @test sort(seen) == sort([(:orphan, :milton), (:ancestor, :doug, :milton),
                                      (:named, :ann)])
            for assertion in collect(values(active_inference().working_memory))
                retract(assertion)
            end
            @test all(node -> node.n[] == 0 && isempty(node.matches),
                      Iterators.flatten(values(active_inference().match_index)))
        end

        # Classes activated later reach the facts and rules already there
        function parent_rules(seen)
            rules = Ruleset()
            @rule (parents, rules) begin
                parent(_c, _p)
                =>
                push!(seen, (_c, _p))
            end
            return rules
        end
        @inference begin
            seen = []
            inference = active_inference()
            activate(parent_rules(seen))
            father = @posit father(doug, milton)
            start_inference()
            @test isempty(seen)
            later = Ruleset()
            @class later father (parent)
            activate(later)
            start_inference()
            @test seen == [(:doug, :milton)]
            retract(father)
            @test all(node -> node.n[] == 0 && isempty(node.matches),
                      Iterators.flatten(values(inference.match_index)))
        end

        # Goals reach the backward rules of their subclasses, but not of their superclasses
        function goal_rules(seen)
            rules = Ruleset()
            @class rules father (parent)
            @class rules mother (parent)
            @class rules parent (ancestor)
            @rule (fathers, rules) begin
                father(_c, _f)
                <=
                dad(_c, _f)
            end
            @rule (parents, rules) begin
                parent(_c, _p)
                <=
                guardian(_c, _p)
            end
            @rule (wants, rules) begin
                person(_x)
                mother(_x, _m)
                =>
                push!(seen, (_x, _m))
            end
            @facts (initial, rules) begin
                dad(doug, milton)
                guardian(milton, ann)
                person(doug)
            end
            return rules
        end
        @inference begin
            seen = []
            activate(goal_rules(seen))
            @test @check(ancestor(doug, _a)) == [bind(:_a => :milton)]
            @test @check(parent(milton, _p)) == [bind(:_p => :ann)]
            @test @check(father(milton, _f)) == Retiform.Bindings[]
            @test @check(mother(doug, _m)) == Retiform.Bindings[]
            start_inference()
            @test isempty(seen)
        end
        # A forward rule waiting on a superclass asks a subclass's backward rule, also when
        # the backward rule, or the class, comes later
        function wants_parent(seen)
            rules = Ruleset()
            @rule (wants, rules) begin
                person(_x)
                parent(_x, _p)
                =>
                push!(seen, (_x, _p))
            end
            @facts (initial, rules) begin
                person(doug)
                mum(doug, margaret)
            end
            return rules
        end
        function mothers()
            rules = Ruleset()
            @rule (mothers, rules) begin
                mother(_c, _m)
                <=
                mum(_c, _m)
            end
            return rules
        end
        function mother_class()
            rules = Ruleset()
            @class rules mother (parent)
            return rules
        end
        for order in ((wants_parent, mother_class, mothers), (wants_parent, mothers, mother_class),
                      (mother_class, mothers, wants_parent))
            @inference begin
                seen = []
                for make in order
                    activate(make === wants_parent ? make(seen) : make())
                    start_inference()
                end
                @test seen == [(:doug, :margaret)]
            end
        end
        # A goal posted before the class is matched against the subclass's rules then
        @inference begin
            activate(mothers())
            @posit mum(doug, margaret)
            @test @check(parent(doug, _p)) == Retiform.Bindings[]
            activate(mother_class())
            @test @check(parent(doug, _p)) == [bind(:_p => :margaret)]
        end
    end

    @testset "Simple Goal Test example" begin
        # The example writes its rule network graph, so run it in an empty folder
        example = load_example("Simple_Goal_Test.jl")
        output = cd(mktempdir()) do
            mktemp() do path, io
                redirect_stdout(io) do
                    run_main(example)
                end
                close(io)
                read(path, String)
            end
        end
        @test contains(output, "+++ g-1: bad_mood(alison)")
        # A rule instance shows the goal it proves as g-<number>
        @test contains(output, "==> rule_4(0:4): ([f-5, g-1], {_name=>alison(Symbol)})")
        @test contains(output, "\nAlison is in a bad mood.\n")
        @test contains(output, "+++ g-5: bad_mood(bob)")
        @test contains(output, "\nBob is not (known to be) in a bad mood.\n")
        @test isnothing(Retiform.current_inference)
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
        @test isnothing(Retiform.current_inference)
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
        @test isnothing(Retiform.current_inference)
    end

    @testset "Ancestors classes example" begin
        example = load_example("AncestorsClasses.jl")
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
        ancestors(output) = filter(contains("is an ancestor of"), split(output, '\n'))

        lines = ancestors(run_example("penelope"))
        @test length(lines) == 10
        @test Set(lines) == Set([
            "jessica is an ancestor of penelope (mother)",
            "jeremy is an ancestor of penelope (father)",
            "mary_elizabeth is an ancestor of penelope (ancestor)",
            "homer is an ancestor of penelope (ancestor)",
            "jenny is an ancestor of penelope (ancestor)",
            "steven is an ancestor of penelope (ancestor)",
            "stephanie is an ancestor of penelope (ancestor)",
            "loree is an ancestor of penelope (ancestor)",
            "john is an ancestor of penelope (ancestor)",
            "jason is an ancestor of penelope (ancestor)"])
        @test ancestors(run_example("loree")) == ["jason is an ancestor of loree (father)"]
        @test isempty(ancestors(run_example("nobody")))
        @test isnothing(Retiform.current_inference)
    end

    @testset "Ancestors classes backward example" begin
        example = load_example("AncestorsClassesBackward.jl")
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
        ancestors(output) = filter(contains("is an ancestor of"), split(output, '\n'))

        output = run_example("penelope")
        @test Set(ancestors(output)) == Set(
            "$a is an ancestor of penelope"
            for a in (:jessica, :jeremy, :mary_elizabeth, :homer, :jenny, :steven,
                      :stephanie, :loree, :john, :jason))
        @test length(ancestors(output)) == 10
        @test contains(output, "Found 10 ancestors in 13 rules fired")
        output = run_example("loree")
        @test ancestors(output) == ["jason is an ancestor of loree"]
        @test contains(output, "Found 1 ancestor in 0 rules fired")
        output = run_example("nobody")
        @test isempty(ancestors(output))
        @test contains(output, "Found 0 ancestors in 0 rules fired")
        @test isnothing(Retiform.current_inference)
    end

    @testset "Reactor example" begin
        # Run the example, entering the lines on stdin, and return its output
        reactor = load_example("ReactorFields.jl")
        function run_example(lines...)
            mktemp() do output_path, output
                mktemp() do input_path, input
                    foreach(line -> println(input, line), lines)
                    close(input)
                    open(input_path) do input
                        redirect_stdio(stdin=input, stdout=output) do
                            run_main(reactor)
                        end
                    end
                end
                close(output)
                read(output_path, String)
            end
        end
        # The readings, in the order the program asks for them: an id, hpis status, the old
        # and new sg level, pcs temperature, pcs pressure, and containment pressure, then
        # steam flow, feedwater flow, and containment radiation
        readings(; hpis="off", steam=50, sg=(50, 50), temperature=(50, 50),
                 pressure=(50, 50), feedwater=50) =
            ("run", hpis, sg..., temperature..., pressure..., 50, 50, steam, feedwater, 50)
        conclusions(output) = filter(contains(r"^(Rule|No diagnosis)"), split(output, '\n'))

        # Loss of feedwater: pcs temperature increasing and feedwater flow low. Then ask
        # each kind of question, and an empty line to end them.
        output = run_example(readings(temperature=(50, 60), feedwater=20)...,
                             "facts", "low", "increasing", "nominal", "")
        @test conclusions(output) == [
            "Rule classify-increasing concludes that pcs temperature is increasing",
            "Rule classify-low concludes that feedwater flow is low",
            "Rule classify-steady concludes that containment pressure is steady",
            "Rule classify-steady concludes that pcs pressure is steady",
            "Rule classify-steady concludes that sg level is steady",
            "Rule classify-nominal concludes that containment radiation is nominal",
            "Rule classify-nominal concludes that steam flow is nominal",
            "Rule 2 concludes:    pcs heat-transfer inadequate",
            "Rule 5 concludes accident is loss of feedwater"]
        for line in ("Fact used: rule_2 used pcs temperature increasing",
                     "Fact used: rule_5 used pcs heat_transfer inadequate",
                     "Fact used: rule_5 used feedwater flow low",
                     "low: feedwater flow 20",
                     "increasing: pcs temperature changed 10",
                     "nominal: steam flow 50",
                     "nominal: containment radiation 50")
            @test contains(output, line)
        end

        # Steam generator tube rupture: pcs pressure decreasing with hpis on, and sg level
        # increasing. An answer that isn't on or off, or isn't a number, is asked again.
        output = run_example("run", "maybe", "on", "lots", 40, 60, 50, 50, 60, 40, 50, 50,
                             50, 50, 50, "none")
        @test count("Enter value for hpis [on, off]: ", output) == 2
        @test count("Enter old value for sg level [1..100]: ", output) == 2
        @test conclusions(output)[end-1:end] == [
            "Rule 1 concludes:    pcs integrity challenged",
            "Rule 8 concludes accident is steam generator tube rupture"]

        # Steam line break: sg level decreasing and steam flow high
        output = run_example(readings(steam=90, sg=(60, 40))..., "high", "none")
        @test conclusions(output)[end-1:end] == [
            "Rule 3 concludes:    sg inventory inadequate",
            "Rule 9 concludes accident is steam line break"]
        @test contains(output, "high: steam flow 90")

        # Nothing abnormal. The end of the input ends the questions.
        output = run_example(readings()...)
        @test conclusions(output)[end] == "No diagnosis"
        @test contains(output, "Starting explanations")

        # The end of the input while reading the readings is an error
        @test_throws ErrorException("no more input") run_example("run", "on")
        @test isnothing(Retiform.current_inference)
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
            rules = Retiform.Ruleset(:consistency)
            Retiform.@rule (join2, rules) begin
                p(_x)
                q(_x, _y)
                =>
                nothing
            end
            Retiform.@rule (join_constraint, rules) begin
                p(_x)
                q(_z, _y > _x)
                =>
                nothing
            end
            Retiform.@rule (not_blocked, rules) begin
                p(_x)
                no(b(_x))
                =>
                nothing
            end
            Retiform.@rule (all_bigger, rules) begin
                p(_x)
                all(q(_, _y:(_y > _x)))
                =>
                nothing
            end
            Retiform.@rule (none_first, rules) begin
                no(b(_))
                q(_x, _)
                =>
                nothing
            end
            Retiform.@rule (all_first, rules) begin
                all(p(_x:(_x > 0)))
                =>
                nothing
            end
            Retiform.@rule (some_q, rules) begin
                p(_x)
                any(q(_x, _))
                =>
                nothing
            end
            Retiform.@rule (not_all_bigger, rules) begin
                p(_x)
                notall(q(_, _y:(_y > _x)))
                =>
                nothing
            end
            Retiform.@rule (any_first, rules) begin
                any(b(_))
                q(_x, _)
                =>
                nothing
            end
            Retiform.@rule (notall_first, rules) begin
                notall(p(_x:(_x > 0)))
                =>
                nothing
            end
            Retiform.@rule (same_twice, rules) begin
                p(_x)
                p(_y > _x)
                =>
                nothing
            end
            # Throws a ConstraintError for q(bad, ...)
            Retiform.@rule (throws, rules) begin
                q(_x:(_x % 2 == 0), _)
                =>
                nothing
            end
            Retiform.@rule (bound, rules) begin
                _f = p(_x)
                no(q(_x, _x))
                =>
                nothing
            end
            Retiform.@rule (empty, rules) begin
                =>
                nothing
            end
            # Backward chaining: the forward rule posts goals for g, which the backward rule
            # proves when a query runs it
            Retiform.@rule (proves_g, rules) begin
                g(_x)
                <=
                p(_x)
                q(_x, _)
            end
            Retiform.@rule (wants_g, rules) begin
                p(_x)
                any(g(_x))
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
                      isnothing(m.goal) ? nothing : m.goal.pattern,
                      Set(k => value(v) for (k, v) in m.bindings))
                     for m in node.matches)
                 for node in inference.rule_nodes
                 # Its matches depend on the goals posted, and so on history
                 if node.rule.direction !== :backward)
        end

        # Return whether every match of a backward rule is either on the agenda or has proved
        # its fact. If the fact has been retracted, the match waits to be wanted again.
        function proved_consistent(inference)
            all(inference.rule_nodes) do node
                node.rule.direction === :backward || return true
                goal = node.rule.preconditions[1].match_pattern
                all(node.join_node.matches) do m
                    fact = (pattern -> Fact(pattern.predicate, pattern.arguments))(
                        Retiform.substitute(goal, m.bindings))
                    m in node.matches || m in get(node.spent, fact, Retiform.Match[])
                end
            end
        end

        function random_fact(rng)
            value() = rand(rng, -1:3)
            k = rand(rng, 1:10)
            k <= 4 ? Fact(:p, (value(),)) :
            k <= 8 ? Fact(:q, (rand(rng) < 0.1 ? :bad : value(), value())) :
                     Fact(:b, (value(),))
        end

        # Return whether the inference is consistent, the number of constraint errors, and
        # the number of facts proved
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
            inference = Retiform.Inference()
            Retiform.@inference inference begin
                for step in 0:steps
                    step == activate_at && catch_constraint_error(() -> Retiform.activate(rules))
                    step == start_at && Retiform.start_inference(iterations=0)
                    if rand(rng) < 0.1
                        # A query, which runs backward rule instances only
                        query = Pattern(:g, (rand(rng) < 0.5 ? :_x : rand(rng, -1:3),))
                        catch_constraint_error(() -> Retiform.check(query))
                    elseif rand(rng) < 0.65 || isempty(inference.working_memory)
                        catch_constraint_error(() -> Retiform.assert(random_fact(rng)))
                    else
                        Retiform.retract(rand(rng, collect(values(inference.working_memory))))
                    end
                end
                activate_at > steps && catch_constraint_error(() -> Retiform.activate(rules))
                Retiform.start_inference(iterations=0)
            end
            # Build an inference from scratch: the facts, then the rules
            fresh = Retiform.Inference()
            Retiform.@inference fresh begin
                foreach(Retiform.assert, [a.fact for a in values(inference.working_memory)])
                catch_constraint_error(() -> Retiform.activate(rules))
                Retiform.start_inference(iterations=0)
            end
            # The agenda holds an instance for each match of each rule node, which the rule
            # node records
            agenda_consistent = all(inference.rule_nodes) do node
                agenda = Retiform.agenda_for(inference, node.rule)
                instances = (i for queue in values(agenda) for i in queue)
                Set(i.match for i in instances if i.rule_node === node) ==
                    Set(node.matches) == Set(keys(node.instances))
            end
            return rule_matches(inference) == rule_matches(fresh) && agenda_consistent &&
                   indexes_consistent(inference) && proved_consistent(inference),
                   errors,
                   count(a -> a.fact.predicate === :g, values(inference.working_memory))
        end

        # Return whether every node's indexes hold exactly its matches
        function indexes_consistent(inference)
            indexed(index) = [m for bucket in values(index) for m in bucket]
            same(index, node) = (all(!isempty, values(index)) &&
                                 sort(string.(indexed(index))) == sort(string.(node.matches)))
            match_nodes = reduce(vcat, [collect(values(inference.match_index));
                                        collect(values(inference.goal_index))]; init=[])
            join_nodes = Set{Retiform.JoinNode}()
            pending = Any[inference.initial_join]
            while !isempty(pending)
                node = pop!(pending)
                node isa Retiform.JoinNode && node !== inference.initial_join &&
                    push!(join_nodes, node)
                append!(pending, node.successors)
            end
            binding_nodes = filter(node -> node isa Retiform.BindingJoinNode, join_nodes)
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
                    all(m -> isequal(Retiform.join_key(memory, m), key), bucket) &&
                    issorted([get(order, m, 0) for m in bucket])
            end && Set(m for bucket in values(side) for m in bucket) == Set(input.matches)
        end

        results = [trial(seed) for seed in 1:500]
        @test isempty([seed for (seed, (consistent, _, _)) in enumerate(results)
                       if !consistent])
        @test sum(r -> r[2], results) > 0 # failed assertions were undone
        @test sum(r -> r[3], results) > 0 # queries proved facts
    end
end
