; id: isValidBlockSpan
; claim: formal contract and trap-freedom proof for BlockIndex.isValidBlockSpan(startOffset:endOffset:sourceCount:)
; expect: sat unsat
(set-logic QF_BV)
(declare-const |startOffset| (_ BitVec 64))
(declare-const |endOffset| (_ BitVec 64))
(declare-const |sourceCount| (_ BitVec 64))

; obligation: isValidBlockSpan_non_vacuity (preconditions of `BlockIndex.isValidBlockSpan(startOffset:endOffset:sourceCount:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvsge |startOffset| (_ bv0 64)) (bvsge |endOffset| (_ bv0 64)) (bvsge |sourceCount| (_ bv0 64))))
(check-sat)
(pop)

; obligation: isValidBlockSpan_ensures_1 (postcondition `implies(result, startOffset <= endOffset && endOffset <= sourceCount)` holds on all exit paths)
(push)
(assert (and (and (bvsge |startOffset| (_ bv0 64)) (bvsge |endOffset| (_ bv0 64)) (bvsge |sourceCount| (_ bv0 64))) (not (=> (and (bvsle |startOffset| |endOffset|) (bvsle |endOffset| |sourceCount|)) (and (bvsle |startOffset| |endOffset|) (bvsle |endOffset| |sourceCount|))))))
(check-sat)
(pop)
