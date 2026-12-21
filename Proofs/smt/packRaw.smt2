; id: packRaw
; claim: formal contract and trap-freedom proof for BlockIndex.packRaw(startOffset:endOffset:)
; expect: sat unsat unsat unsat unsat
(set-logic QF_BV)
(declare-const |startOffset| (_ BitVec 64))
(declare-const |endOffset| (_ BitVec 64))

; obligation: packRaw_non_vacuity (preconditions of `BlockIndex.packRaw(startOffset:endOffset:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvule |startOffset| (_ bv4294967295 64)) (bvule |endOffset| (_ bv4294967295 64))))
(check-sat)
(pop)

; obligation: packRaw_trap-freedom_1 (shift amount is within 0..<64)
(push)
(assert (and (and (bvule |startOffset| (_ bv4294967295 64)) (bvule |endOffset| (_ bv4294967295 64))) (not (bvult (_ bv32 64) (_ bv64 64)))))
(check-sat)
(pop)

; obligation: packRaw_ensures_1 (postcondition `(result & 0xFFFF_FFFF) == startOffset` holds on all exit paths)
(push)
(assert (and (and (bvule |startOffset| (_ bv4294967295 64)) (bvule |endOffset| (_ bv4294967295 64))) (not (= (bvand (bvor |startOffset| (ite (bvult (_ bv32 64) (_ bv64 64)) (bvshl |endOffset| (_ bv32 64)) (_ bv0 64))) (_ bv4294967295 64)) |startOffset|))))
(check-sat)
(pop)

; obligation: packRaw_ensures_2 (postcondition `(result >> 32) == endOffset` holds on all exit paths)
(push)
(assert (and (and (bvule |startOffset| (_ bv4294967295 64)) (bvule |endOffset| (_ bv4294967295 64))) (not (= (ite (bvult (_ bv32 64) (_ bv64 64)) (bvlshr (bvor |startOffset| (ite (bvult (_ bv32 64) (_ bv64 64)) (bvshl |endOffset| (_ bv32 64)) (_ bv0 64))) (_ bv32 64)) (_ bv0 64)) |endOffset|))))
(check-sat)
(pop)

; obligation: packRaw_trap-freedom_2 (shift amount is within 0..<64)
(push)
(assert (and (and (bvule |startOffset| (_ bv4294967295 64)) (bvule |endOffset| (_ bv4294967295 64))) (not (bvult (_ bv32 64) (_ bv64 64)))))
(check-sat)
(pop)
