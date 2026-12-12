; id: startRaw
; claim: formal contract and trap-freedom proof for BlockIndex.startRaw(_:)
; expect: unsat
(set-logic QF_BV)
(declare-const |slot| (_ BitVec 64))

; obligation: startRaw_ensures_1 (postcondition `result <= 4294967295` holds on all exit paths)
(push)
(assert (and true (not (bvule (bvand |slot| (_ bv4294967295 64)) (_ bv4294967295 64)))))
(check-sat)
(pop)
