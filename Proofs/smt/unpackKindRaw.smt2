; id: unpackKindRaw
; claim: formal contract and trap-freedom proof for Slot.unpackKindRaw(_:)
; expect: sat unsat unsat
(set-logic QF_BV)
(declare-const |aux| (_ BitVec 64))

; obligation: unpackKindRaw_non_vacuity (preconditions of `Slot.unpackKindRaw(_:)` are satisfiable (non-vacuous))
(push)
(assert true)
(check-sat)
(pop)

; obligation: unpackKindRaw_trap-freedom_1 (shift amount is within 0..<64)
(push)
(assert (and true (not (bvult (_ bv22 64) (_ bv64 64)))))
(check-sat)
(pop)

; obligation: unpackKindRaw_ensures_1 (postcondition `result <= aux` holds on all exit paths)
(push)
(assert (and true (not (bvule (ite (bvult (_ bv22 64) (_ bv64 64)) (bvlshr |aux| (_ bv22 64)) (_ bv0 64)) |aux|))))
(check-sat)
(pop)
