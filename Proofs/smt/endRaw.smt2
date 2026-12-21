; id: endRaw
; claim: formal contract and trap-freedom proof for BlockIndex.endRaw(_:)
; expect: sat unsat unsat
(set-logic QF_BV)
(declare-const |slot| (_ BitVec 64))

; obligation: endRaw_non_vacuity (preconditions of `BlockIndex.endRaw(_:)` are satisfiable (non-vacuous))
(push)
(assert true)
(check-sat)
(pop)

; obligation: endRaw_trap-freedom_1 (shift amount is within 0..<64)
(push)
(assert (and true (not (bvult (_ bv32 64) (_ bv64 64)))))
(check-sat)
(pop)

; obligation: endRaw_ensures_1 (postcondition `result <= slot` holds on all exit paths)
(push)
(assert (and true (not (bvule (ite (bvult (_ bv32 64) (_ bv64 64)) (bvlshr |slot| (_ bv32 64)) (_ bv0 64)) |slot|))))
(check-sat)
(pop)
