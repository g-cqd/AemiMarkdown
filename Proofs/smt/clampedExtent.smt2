; id: clampedExtent
; claim: formal contract and trap-freedom proof for MathScene.clampedExtent(_:)
; expect: sat unsat unsat unsat
(set-logic QF_BV)
(declare-const |extent| (_ BitVec 64))

; obligation: clampedExtent_non_vacuity (preconditions of `MathScene.clampedExtent(_:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvsge |extent| (bvneg (_ bv1000000 64))) (bvsle |extent| (_ bv1000000 64))))
(check-sat)
(pop)

; obligation: clampedExtent_ensures_1 (postcondition `result >= 0` holds on all exit paths)
(push)
(assert (or (and (and (and (bvsge |extent| (bvneg (_ bv1000000 64))) (bvsle |extent| (_ bv1000000 64))) (bvslt |extent| (_ bv0 64))) (not (bvsge (_ bv0 64) (_ bv0 64)))) (and (and (and (bvsge |extent| (bvneg (_ bv1000000 64))) (bvsle |extent| (_ bv1000000 64))) (not (bvslt |extent| (_ bv0 64)))) (not (bvsge |extent| (_ bv0 64))))))
(check-sat)
(pop)

; obligation: clampedExtent_ensures_2 (postcondition `implies(extent >= 0, result == extent)` holds on all exit paths)
(push)
(assert (or (and (and (and (bvsge |extent| (bvneg (_ bv1000000 64))) (bvsle |extent| (_ bv1000000 64))) (bvslt |extent| (_ bv0 64))) (not (=> (bvsge |extent| (_ bv0 64)) (= (_ bv0 64) |extent|)))) (and (and (and (bvsge |extent| (bvneg (_ bv1000000 64))) (bvsle |extent| (_ bv1000000 64))) (not (bvslt |extent| (_ bv0 64)))) (not (=> (bvsge |extent| (_ bv0 64)) (= |extent| |extent|))))))
(check-sat)
(pop)

; obligation: clampedExtent_ensures_3 (postcondition `implies(extent < 0, result == 0)` holds on all exit paths)
(push)
(assert (or (and (and (and (bvsge |extent| (bvneg (_ bv1000000 64))) (bvsle |extent| (_ bv1000000 64))) (bvslt |extent| (_ bv0 64))) (not (=> (bvslt |extent| (_ bv0 64)) (= (_ bv0 64) (_ bv0 64))))) (and (and (and (bvsge |extent| (bvneg (_ bv1000000 64))) (bvsle |extent| (_ bv1000000 64))) (not (bvslt |extent| (_ bv0 64)))) (not (=> (bvslt |extent| (_ bv0 64)) (= |extent| (_ bv0 64)))))))
(check-sat)
(pop)
