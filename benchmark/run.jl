# Timing study: Retiform.jl against the Racket Inference Collection.
#
# Runs the same three programs on both engines and prints a table of median times, memory
# allocated, and rules fired. From the repository root:
#
#     julia --project=. benchmark/run.jl [repeats] [benchmark ...]
#
# repeats defaults to 3; the benchmarks are towers, fizzbuzz and ancestors (all by default).
# Each side warms up with a small run first, so Julia's compilation and Racket's module
# loading are not timed. The Racket side needs two environment variables:
#
#     INFERENCE_COLLECTS  the directory holding the collection's inference folder, so that
#                         inference/trunk/inference is the collection's inference.ss
#     RACKET              the racket executable (default: racket on the path, or
#                         C:\Program Files\Racket\racket.exe)

using Retiform
using Printf

include("towers.jl")
include("fizzbuzz.jl")
include("ancestors.jl")

struct Run
    seconds::Float64
    bytes::Int
    gc_seconds::Float64
    fired::Int
end

struct Benchmark
    name::String
    size::Int
    description::String
    warmup::Function
    run::Function
    racket_file::String
    # Racket counts a rule after its action returns, so a run that ends in succeed() counts
    # one rule fewer there.
    racket_fired_offset::Int
end

const BENCHMARKS = [
    Benchmark("towers", 14, "Towers of Hanoi, 14 rings",
              () -> TowersBench.run(3), TowersBench.run, "towers.rkt", -1),
    Benchmark("fizzbuzz", 1_000_000, "Fizzbuzz to 1,000,000",
              () -> FizzbuzzBench.run(1_000), FizzbuzzBench.run, "fizzbuzz.rkt", 0),
    Benchmark("ancestors", 10_000, "Ancestors, 10,000 times",
              () -> AncestorsBench.run(1), AncestorsBench.run, "ancestors.rkt", 0),
]

function median(xs)
    s = sort(xs)
    n = length(s)
    isodd(n) ? s[(n + 1) ÷ 2] : (s[n ÷ 2] + s[n ÷ 2 + 1]) / 2
end

function run_julia(bench::Benchmark, repeats)
    bench.warmup()
    map(1:repeats) do _
        GC.gc()
        stats = @timed bench.run(bench.size)
        run = Run(stats.time, stats.bytes, stats.gctime, stats.value)
        @printf("  julia  %8.3f s %10.1f MiB  gc %6.3f s  %d rules fired\n",
                run.seconds, run.bytes / 2^20, run.gc_seconds, run.fired)
        run
    end
end

function racket_command()
    racket = get(ENV, "RACKET", "")
    isempty(racket) || return racket
    found = Sys.which("racket")
    !isnothing(found) && return found
    default = raw"C:\Program Files\Racket\racket.exe"
    isfile(default) && return default
    error("Racket not found: set RACKET to the racket executable")
end

function racket_collects()
    collects = get(ENV, "INFERENCE_COLLECTS", "")
    isempty(collects) &&
        error("Set INFERENCE_COLLECTS to the directory holding the collection's inference folder")
    isfile(joinpath(collects, "inference", "trunk", "inference.ss")) ||
        error("No inference/trunk/inference.ss in INFERENCE_COLLECTS ($collects)")
    collects
end

function run_racket(bench::Benchmark, repeats)
    file = joinpath(@__DIR__, "racket", bench.racket_file)
    cmd = `$(racket_command()) -S $(racket_collects()) $file $repeats $(bench.size)`
    runs = Run[]
    for line in eachline(cmd)
        fields = split(line)
        if fields[1] == "run"
            run = Run(parse(Float64, fields[2]), parse(Int, fields[3]),
                      parse(Float64, fields[4]), parse(Int, fields[5]))
            @printf("  racket %8.3f s %10.1f MiB  gc %6.3f s  %d rules fired\n",
                    run.seconds, run.bytes / 2^20, run.gc_seconds, run.fired)
            push!(runs, run)
        end
    end
    length(runs) == repeats || error("Racket $(bench.name) gave $(length(runs)) runs, not $repeats")
    runs
end

function racket_version()
    strip(read(`$(racket_command()) -e "(display (version))"`, String))
end

function main(args)
    repeats = isempty(args) ? 3 : parse(Int, args[1])
    names = length(args) > 1 ? args[2:end] : [b.name for b in BENCHMARKS]
    benches = filter(b -> b.name in names, BENCHMARKS)
    length(benches) == length(names) ||
        error("Unknown benchmark in $names; the benchmarks are $([b.name for b in BENCHMARKS])")

    println("Retiform $(pkgversion(Retiform)) on Julia $VERSION, ",
            "Inference Collection on Racket $(racket_version())")
    println(strip(Sys.cpu_info()[1].model), ", ", Sys.CPU_THREADS, " threads, ", Sys.MACHINE)
    println("Median of $repeats runs after a warm-up\n")

    results = map(benches) do bench
        println(bench.description)
        julia = run_julia(bench, repeats)
        racket = run_racket(bench, repeats)
        julia_fired = julia[1].fired
        racket_fired = racket[1].fired - bench.racket_fired_offset
        julia_fired == racket_fired ||
            @warn "$(bench.name): Julia fired $julia_fired rules, Racket $(racket[1].fired)"
        println()
        (bench, julia, racket)
    end

    println("| Benchmark | Rules fired | Retiform | Racket | Racket ÷ Retiform | ",
            "Retiform alloc | Racket alloc |")
    println("|---|---:|---:|---:|---:|---:|---:|")
    for (bench, julia, racket) in results
        jt = median([r.seconds for r in julia])
        rt = median([r.seconds for r in racket])
        jb = median([r.bytes for r in julia])
        rb = median([r.bytes for r in racket])
        @printf("| %s | %d | %.2f s | %.2f s | %.2f | %.0f MiB | %.0f MiB |\n",
                bench.description, julia[1].fired, jt, rt, rt / jt, jb / 2^20, rb / 2^20)
    end
end

main(ARGS)
