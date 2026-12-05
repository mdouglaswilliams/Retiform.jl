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
end
