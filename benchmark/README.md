# Timing study: Retiform.jl and the Racket Inference Collection

These benchmarks run the same three rule programs on Retiform and on the Racket Inference
Collection (version 2.8), the engine Retiform descends from:

| Benchmark | Size | Julia | Racket |
|---|---|---|---|
| Towers of Hanoi | 14 rings | [towers.jl](towers.jl) | [racket/towers.rkt](racket/towers.rkt) |
| Fizzbuzz, complexity strategy | to 1,000,000 | [fizzbuzz.jl](fizzbuzz.jl) | [racket/fizzbuzz.rkt](racket/fizzbuzz.rkt) |
| Ancestors | 10,000 times | [ancestors.jl](ancestors.jl) | [racket/ancestors.rkt](racket/ancestors.rkt) |

The Racket programs are the rules of the collection's own `benchmarks` folder. The Julia ones
are the rules of Retiform's examples. Neither prints.

## Running it

You need Racket and a copy of the collection's source. Set `INFERENCE_COLLECTS` to the
directory holding the collection's `inference` folder, so that
`inference/trunk/inference.ss` is in it. Then, from the repository root:

```
julia --project=. benchmark/run.jl [repeats] [benchmark ...]
```

`repeats` defaults to 3. The benchmarks are `towers`, `fizzbuzz` and `ancestors`, and all
three run by default. If `racket` isn't on the path or in `C:\Program Files\Racket`, set
`RACKET` to the executable.

## How it measures

- Each side warms up with a small run first, so Julia's compilation and Racket's loading of
  the collection are not timed. Towers uses 3 rings, ancestors runs once, and fizzbuzz counts
  to 1,000 with a ruleset of its own, since the limit is a constant in a rule.
- Each timed run follows a full garbage collection. Julia uses `@timed`, and Racket the
  wall-clock milliseconds and `(current-memory-use 'cumulative)`. The table gives the
  medians.
- The driver checks that both engines fired the same number of rules. Racket counts a rule
  only after its action returns, so for towers, which ends with `succeed`, it counts one
  fewer.
