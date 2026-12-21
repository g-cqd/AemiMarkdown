; id: blockByteLength
; claim: formal contract and trap-freedom proof for BlockIndex.blockByteLength(startOffset:endOffset:)
; expect: sat unsat unsat unsat unsat
(set-logic QF_BV)
(declare-const |startOffset| (_ BitVec 64))
(declare-const |endOffset| (_ BitVec 64))

; obligation: blockByteLength_non_vacuity (preconditions of `BlockIndex.blockByteLength(startOffset:endOffset:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvsge |startOffset| (_ bv0 64)) (bvsge |endOffset| |startOffset|)))
(check-sat)
(pop)

; obligation: blockByteLength_trap-freedom_1 (checked `-` does not overflow)
(push)
(assert (and (and (bvsge |startOffset| (_ bv0 64)) (bvsge |endOffset| |startOffset|)) (not (= (bvsub ((_ sign_extend 1) |endOffset|) ((_ sign_extend 1) |startOffset|)) ((_ sign_extend 1) ((_ extract 63 0) (bvsub ((_ sign_extend 1) |endOffset|) ((_ sign_extend 1) |startOffset|))))))))
(check-sat)
(pop)

; obligation: blockByteLength_ensures_1 (postcondition `result >= 0` holds on all exit paths)
(push)
(assert (and (and (bvsge |startOffset| (_ bv0 64)) (bvsge |endOffset| |startOffset|)) (not (bvsge (bvsub |endOffset| |startOffset|) (_ bv0 64)))))
(check-sat)
(pop)

; obligation: blockByteLength_ensures_2 (postcondition `startOffset + result == endOffset` holds on all exit paths)
(push)
(assert (and (and (bvsge |startOffset| (_ bv0 64)) (bvsge |endOffset| |startOffset|)) (not (= (bvadd |startOffset| (bvsub |endOffset| |startOffset|)) |endOffset|))))
(check-sat)
(pop)

; obligation: blockByteLength_trap-freedom_2 (checked `+` does not overflow)
(push)
(assert (and (and (bvsge |startOffset| (_ bv0 64)) (bvsge |endOffset| |startOffset|)) (not (= (bvadd ((_ sign_extend 1) |startOffset|) ((_ sign_extend 1) (bvsub |endOffset| |startOffset|))) ((_ sign_extend 1) ((_ extract 63 0) (bvadd ((_ sign_extend 1) |startOffset|) ((_ sign_extend 1) (bvsub |endOffset| |startOffset|)))))))))
(check-sat)
(pop)
