; id: packRaw
; claim: formal contract and trap-freedom proof for BlockIndex.packRaw(start:end:)
; expect: sat unsat unsat unsat
(set-logic QF_BV)
(declare-const |start| (_ BitVec 64))
(declare-const |end| (_ BitVec 64))

; obligation: packRaw_non_vacuity (preconditions of `BlockIndex.packRaw(start:end:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvule |start| (_ bv4294967295 64)) (bvule |end| (_ bv4294967295 64))))
(check-sat)
(pop)

; obligation: packRaw_trap-freedom_1 (shift amount is within 0..<64)
(push)
(assert (and (and (bvule |start| (_ bv4294967295 64)) (bvule |end| (_ bv4294967295 64))) (not (bvult (_ bv32 64) (_ bv64 64)))))
(check-sat)
(pop)

; obligation: packRaw_ensures_1 (postcondition `(result & 4294967295) == start` holds on all exit paths)
(push)
(assert (and (and (bvule |start| (_ bv4294967295 64)) (bvule |end| (_ bv4294967295 64))) (not (= (bvand (bvor (bvand |start| (_ bv4294967295 64)) (bvshl |end| (_ bv32 64))) (_ bv4294967295 64)) |start|))))
(check-sat)
(pop)

; obligation: packRaw_ensures_2 (postcondition `(result >> 32) == end` holds on all exit paths)
(push)
(assert (and (and (bvule |start| (_ bv4294967295 64)) (bvule |end| (_ bv4294967295 64))) (not (= (bvlshr (bvor (bvand |start| (_ bv4294967295 64)) (bvshl |end| (_ bv32 64))) (_ bv32 64)) |end|))))
(check-sat)
(pop)
