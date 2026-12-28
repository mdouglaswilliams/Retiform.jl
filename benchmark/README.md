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

## Results

On 27 December 2026, on an AMD Ryzen 7 5800X under Windows 11, with Retiform at commit
f2a7bc2 (0.5.0 and the speed-ups below) on Julia 1.13.4, and the Inference Collection 2.8
on Racket 9.4 CS. These are the medians of 3 runs:

| Benchmark | Rules fired | Retiform | Racket | Racket ÷ Retiform | Retiform alloc | Racket alloc |
|---|---:|---:|---:|---:|---:|---:|
| Towers of Hanoi, 14 rings | 131,072 | 15.04 s | 29.85 s | 1.98 | 7.2 GiB | 32.3 GiB |
| Fizzbuzz to 1,000,000 | 2,000,001 | 15.37 s | 41.10 s | 2.67 | 13.7 GiB | 29.3 GiB |
| Ancestors, 10,000 times | 110,000 | 0.84 s | 10.04 s | 11.89 | 1.0 GiB | 11.3 GiB |

The times vary by about 5% from run to run.

- **Fizzbuzz** keeps at most two facts in working memory, and each rule replaces one or two
  of them, so it measures the cost of asserting and retracting a fact.
- **Ancestors** creates an engine, activates the ruleset and fires 11 rules on each of its
  10,000 runs, so it mostly measures setting up an inference.
- **Towers** costs more per rule as the rings increase: from about 33 µs at 8 rings to
  82 µs at 14. Joins on comparisons such as `_size_1 < _size` can't use the join index, so
  each moved ring is compared with every ring. The Inference Collection joins the same
  way.

### The speed-ups the study found

The first run, with Retiform 0.5.0, found Retiform about as fast as Racket on fizzbuzz.
Profiling fizzbuzz then led to two commits:

- 0166a88 makes a constraint error's message only when there is an error, rather than
  formatting the fact on every assert and retract. It also lets `isvariable` and `isfact`
  check a fact without allocating, and reuses the agenda log's vector.
- f2a7bc2 keeps the join indexes' small buckets as vectors, rather than making an ordered
  set for every key.

| Benchmark | Retiform 0.5.0 | After 0166a88 | After f2a7bc2 |
|---|---:|---:|---:|
| Towers of Hanoi, 14 rings | 14.87 s | 13.97 s | 15.04 s |
| Fizzbuzz to 1,000,000 | 37.77 s | 19.53 s | 15.37 s |
| Ancestors, 10,000 times | 1.88 s | 0.93 s | 0.84 s |

Racket's times were the same within 4% in all three runs. Towers' changes are within the
run-to-run variation: run back to back with the same warm-up, the code before and after
f2a7bc2 takes 13.2 to 14.2 s.
