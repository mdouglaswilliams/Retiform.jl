#lang racket/base
;;; Timing for the Racket side of the Retiform timing study.
;;;
;;; (bench-main warmup run) reads two command-line arguments, repeats and size. It calls
;;; (warmup) once, then (run size) repeats times, and prints a line for each run:
;;;   run <seconds> <bytes allocated> <gc seconds> <rules fired>

(provide bench-main)

(define (bench-main warmup run)
  (define args (current-command-line-arguments))
  (define repeats (string->number (vector-ref args 0)))
  (define size (string->number (vector-ref args 1)))
  (printf "warmup ~a~n" (warmup))
  (for ((i (in-range repeats)))
    (collect-garbage)
    (define m0 (current-memory-use 'cumulative))
    (define gc0 (current-gc-milliseconds))
    (define t0 (current-inexact-milliseconds))
    (define fired (run size))
    (define t1 (current-inexact-milliseconds))
    (define gc1 (current-gc-milliseconds))
    (define m1 (current-memory-use 'cumulative))
    (printf "run ~a ~a ~a ~a~n"
            (/ (- t1 t0) 1000.0) (- m1 m0) (/ (- gc1 gc0) 1000.0) fired)
    (flush-output)))
