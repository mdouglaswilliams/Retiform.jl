#lang scheme/base
;;; Towers of Hanoi: the rules of the Inference Collection's benchmarks/bench-towers.ss.

(require inference/trunk/inference "measure.rkt")

(define-ruleset towers-rules)

(define-rule (rule-1 towers-rules)
    (all (ring ? on right))
  ==>
    (succeed))

(define-rule (rule-2 towers-rules)
    (no (move . ?))
    (ring ?size on (?peg (not (eq? ?peg 'right))))
    (no (ring (?size-1 (> ?size-1 ?size))
              on (?peg-1 (not (eq? ?peg-1 'right)))))
  ==>
    (assert `(move ,?size from ,?peg to right)))

(define-rule (rule-3 towers-rules)
    (?move <- (move ?size from ?from to ?to))
    (?ring <- (ring ?size on ?from))
    (no (ring (?size-1 (< ?size-1 ?size)) on ?from))
    (no (ring (?size-2 (< ?size-2 ?size)) on ?to))
  ==>
    (replace ?ring `(ring ,?size on ,?to))
    (retract ?move))

(define-rule (rule-4 towers-rules)
    (?move <- (move ?size from ?from to ?to))
    (peg (?other (not (memq ?other (list ?from ?to)))))
    (ring (?size-1 (< ?size-1 ?size))
          on (?peg-1 (not (eq? ?peg-1 ?other))))
    (no (ring (?size-2 (< ?size-1 ?size-2 ?size))
              on (?peg-2 (not (eq? ?peg-2 ?other)))))
  ==>
    (replace ?move `(move ,?size-1 from ,?peg-1 to ,?other)))

;;; Solve the towers with n rings, and return the number of rules fired.
(define (solve-towers n)
  (with-new-inference-environment
   (activate towers-rules)
   (assert '(peg left))
   (assert '(peg middle))
   (assert '(peg right))
   (for ((i (in-range 1 (+ n 1))))
     (assert `(ring ,i on left)))
   (start-inference)
   (current-inference-rules-fired)))

(bench-main (lambda () (solve-towers 3)) solve-towers)
