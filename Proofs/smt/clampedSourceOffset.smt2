; id: clampedSourceOffset
; claim: formal contract and trap-freedom proof for BlockIndex.clampedSourceOffset(_:sourceCount:)
; expect: sat unsat unsat
(set-logic QF_BV)
(declare-const |offset| (_ BitVec 64))
(declare-const |sourceCount| (_ BitVec 64))

; obligation: clampedSourceOffset_non_vacuity (preconditions of `BlockIndex.clampedSourceOffset(_:sourceCount:)` are satisfiable (non-vacuous))
(push)
(assert (bvsge |sourceCount| (_ bv0 64)))
(check-sat)
(pop)

; obligation: clampedSourceOffset_ensures_1 (postcondition `result >= 0` holds on all exit paths)
(push)
(assert (or (and (and (bvsge |sourceCount| (_ bv0 64)) (bvslt |offset| (_ bv0 64))) (not (bvsge (_ bv0 64) (_ bv0 64)))) (and (and (and (bvsge |sourceCount| (_ bv0 64)) (not (bvslt |offset| (_ bv0 64)))) (bvsgt |offset| |sourceCount|)) (not (bvsge |sourceCount| (_ bv0 64)))) (and (and (and (bvsge |sourceCount| (_ bv0 64)) (not (bvslt |offset| (_ bv0 64)))) (not (bvsgt |offset| |sourceCount|))) (not (bvsge |offset| (_ bv0 64))))))
(check-sat)
(pop)

; obligation: clampedSourceOffset_ensures_2 (postcondition `result <= sourceCount` holds on all exit paths)
(push)
(assert (or (and (and (bvsge |sourceCount| (_ bv0 64)) (bvslt |offset| (_ bv0 64))) (not (bvsle (_ bv0 64) |sourceCount|))) (and (and (and (bvsge |sourceCount| (_ bv0 64)) (not (bvslt |offset| (_ bv0 64)))) (bvsgt |offset| |sourceCount|)) (not (bvsle |sourceCount| |sourceCount|))) (and (and (and (bvsge |sourceCount| (_ bv0 64)) (not (bvslt |offset| (_ bv0 64)))) (not (bvsgt |offset| |sourceCount|))) (not (bvsle |offset| |sourceCount|)))))
(check-sat)
(pop)
