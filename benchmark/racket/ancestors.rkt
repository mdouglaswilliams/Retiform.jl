#lang scheme/base
;;; Ancestors: the rules of the Inference Collection's benchmarks/bench-ancestors.ss.

(require inference/trunk/inference "measure.rkt")

(define-ruleset ancestors-ruleset)

(define-rule (print-ancestors ancestors-ruleset)
    (?request <- (request ?name))
    (parents ?name ?mother ?father)
  ==>
    (retract ?request)
    (when ?mother
      (assert `(request ,?mother)))
    (when ?father
      (assert `(request ,?father))))

(define-rule (remove-request ancestors-ruleset #:priority -100)
    (?request <- (request ?))
  ==>
    (retract ?request))

;;; Find penelope's ancestors once, and return the number of rules fired.
(define (find-ancestors)
  (with-new-inference-environment
   (activate ancestors-ruleset)
   (assert '(parents penelope jessica jeremy))
   (assert '(parents jessica mary-elizabeth homer))
   (assert '(parents jeremy jenny steven))
   (assert '(parents steven loree john))
   (assert '(parents loree #f jason))
   (assert '(parents homer stephanie #f))
   (assert '(request penelope))
   (start-inference)
   (current-inference-rules-fired)))

;;; Find penelope's ancestors n times, and return the number of rules fired in all.
(define (bench n)
  (for/fold ((fired 0)) ((i (in-range n)))
    (+ fired (find-ancestors))))

(bench-main (lambda () (bench 1)) bench)
