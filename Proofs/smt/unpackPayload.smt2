; id: unpackPayload
; claim: formal contract and trap-freedom proof for Slot.unpackPayload(_:)
; expect: sat unsat unsat
(set-logic QF_BV)
(declare-const |aux| (_ BitVec 64))

; obligation: unpackPayload_non_vacuity (preconditions of `Slot.unpackPayload(_:)` are satisfiable (non-vacuous))
(push)
(assert true)
(check-sat)
(pop)

; obligation: unpackPayload_ensures_1 (postcondition `result <= 0x3F_FFFF` holds on all exit paths)
(push)
(assert (and true (not (bvule (bvand |aux| (_ bv4194303 64)) (_ bv4194303 64)))))
(check-sat)
(pop)

; obligation: unpackPayload_ensures_2 (postcondition `result <= aux` holds on all exit paths)
(push)
(assert (and true (not (bvule (bvand |aux| (_ bv4194303 64)) |aux|))))
(check-sat)
(pop)
