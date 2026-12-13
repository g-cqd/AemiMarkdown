; id: startRaw
; claim: formal contract and trap-freedom proof for BlockIndex.startRaw(_:)
; expect: unsat unsat
(set-logic QF_BV)
(declare-const |slot| (_ BitVec 64))

; obligation: startRaw_ensures_1 (postcondition `result <= 0xFFFF_FFFF` holds on all exit paths)
(push)
(assert (and true (not (bvule (bvand |slot| (_ bv4294967295 64)) (_ bv4294967295 64)))))
(check-sat)
(pop)

; obligation: startRaw_ensures_2 (postcondition `result <= slot` holds on all exit paths)
(push)
(assert (and true (not (bvule (bvand |slot| (_ bv4294967295 64)) |slot|))))
(check-sat)
(pop)
