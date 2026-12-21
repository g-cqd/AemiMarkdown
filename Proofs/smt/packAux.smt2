; id: packAux
; claim: formal contract and trap-freedom proof for Slot.packAux(kind:payload:)
; expect: sat unsat unsat unsat unsat unsat
(set-logic QF_BV)
(declare-const |kind| (_ BitVec 64))
(declare-const |payload| (_ BitVec 64))

; obligation: packAux_non_vacuity (preconditions of `Slot.packAux(kind:payload:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvule |kind| (_ bv63 64)) (bvule |payload| (_ bv4194303 64))))
(check-sat)
(pop)

; obligation: packAux_trap-freedom_1 (shift amount is within 0..<64)
(push)
(assert (and (and (bvule |kind| (_ bv63 64)) (bvule |payload| (_ bv4194303 64))) (not (bvult (_ bv22 64) (_ bv64 64)))))
(check-sat)
(pop)

; obligation: packAux_ensures_1 (postcondition `(result >> 22) == kind` holds on all exit paths)
(push)
(assert (and (and (bvule |kind| (_ bv63 64)) (bvule |payload| (_ bv4194303 64))) (not (= (ite (bvult (_ bv22 64) (_ bv64 64)) (bvlshr (bvor (ite (bvult (_ bv22 64) (_ bv64 64)) (bvshl |kind| (_ bv22 64)) (_ bv0 64)) |payload|) (_ bv22 64)) (_ bv0 64)) |kind|))))
(check-sat)
(pop)

; obligation: packAux_ensures_2 (postcondition `(result & 0x3F_FFFF) == payload` holds on all exit paths)
(push)
(assert (and (and (bvule |kind| (_ bv63 64)) (bvule |payload| (_ bv4194303 64))) (not (= (bvand (bvor (ite (bvult (_ bv22 64) (_ bv64 64)) (bvshl |kind| (_ bv22 64)) (_ bv0 64)) |payload|) (_ bv4194303 64)) |payload|))))
(check-sat)
(pop)

; obligation: packAux_ensures_3 (postcondition `result <= 0xFFF_FFFF` holds on all exit paths)
(push)
(assert (and (and (bvule |kind| (_ bv63 64)) (bvule |payload| (_ bv4194303 64))) (not (bvule (bvor (ite (bvult (_ bv22 64) (_ bv64 64)) (bvshl |kind| (_ bv22 64)) (_ bv0 64)) |payload|) (_ bv268435455 64)))))
(check-sat)
(pop)

; obligation: packAux_trap-freedom_2 (shift amount is within 0..<64)
(push)
(assert (and (and (bvule |kind| (_ bv63 64)) (bvule |payload| (_ bv4194303 64))) (not (bvult (_ bv22 64) (_ bv64 64)))))
(check-sat)
(pop)
