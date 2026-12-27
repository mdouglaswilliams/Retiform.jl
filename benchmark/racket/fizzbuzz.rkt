#lang scheme/base
;;; Fizzbuzz: the rules of the Inference Collection's benchmarks/bench-fizzbuzz.ss.

(require inference/trunk/inference "measure.rkt")

;;; The limit is a constant in the terminate rule, so there is a ruleset for each limit: a
;;; small one to warm up with and the benchmark's.
(define-syntax-rule (define-fizzbuzz-rules fizzbuzz-rules limit)
  (begin
    (define-ruleset fizzbuzz-rules)

    (define-rule (initialize fizzbuzz-rules)
        (start)
      ==>
        (assert '(step classify))
        (assert '(number 1)))

    (define-rule (fizz fizzbuzz-rules)
        (?step <- (step classify))
        (number (?n (= (modulo ?n 3) 0)))
      ==>
        (replace ?step '(step increment)))

    (define-rule (buzz fizzbuzz-rules)
        (?step <- (step classify))
        (number (?n (= (modulo ?n 5) 0)))
      ==>
        (replace ?step '(step increment)))

    (define-rule (fizzbuzz fizzbuzz-rules)
        (?step <- (step classify))
        (number (?n (= (modulo ?n 3) 0)))
        (number (?n (= (modulo ?n 5) 0)))
      ==>
        (replace ?step '(step increment)))

    (define-rule (number fizzbuzz-rules)
        (?step <- (step classify))
        (number ?n)
      ==>
        (replace ?step '(step increment)))

    (define-rule (increment fizzbuzz-rules)
        (?step <- (step increment))
        (?number <- (number ?n))
      ==>
        (replace ?number `(number ,(+ ?n 1)))
        (replace ?step '(step classify)))

    (define-rule (terminate fizzbuzz-rules #:priority 100)
        (?step <- (step increment))
        (?number <- (number limit))
      ==>
        (retract ?number)
        (retract ?step))))

(define-fizzbuzz-rules warmup-rules 1000)
(define-fizzbuzz-rules fizzbuzz-rules 1000000)

;;; Count to the ruleset's limit, and return the number of rules fired.
(define (count-with rules)
  (with-new-inference-environment
   (current-inference-strategy 'complexity)
   (activate rules)
   (start-inference)
   (current-inference-rules-fired)))

(bench-main (lambda () (count-with warmup-rules))
            (lambda (limit)
              (unless (= limit 1000000)
                (error 'fizzbuzz "the limit must be 1000000, given ~a" limit))
              (count-with fizzbuzz-rules)))
