; id: endRaw
; claim: formal contract and trap-freedom proof for BlockIndex.endRaw(_:)
; expect: unsat unsat
(set-logic QF_BV)
(declare-const |slot| (_ BitVec 64))

; obligation: endRaw_trap-freedom_1 (shift amount is within 0..<64)
(push)
(assert (and true (not (bvult (_ bv32 64) (_ bv64 64)))))
(check-sat)
(pop)

; obligation: endRaw_ensures_1 (postcondition `result <= 4294967295` holds on all exit paths)
(push)
(assert (and true (not (bvule (bvlshr |slot| (_ bv32 64)) (_ bv4294967295 64)))))
(check-sat)
(pop)
