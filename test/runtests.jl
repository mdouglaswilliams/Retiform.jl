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
end
