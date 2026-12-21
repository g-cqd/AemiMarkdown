; id: budgetAdmits
; claim: formal contract and trap-freedom proof for MathLimits.budgetAdmits(nodes:maxNodes:depth:maxDepth:)
; expect: sat unsat unsat unsat unsat
(set-logic QF_BV)
(declare-const |nodes| (_ BitVec 64))
(declare-const |maxNodes| (_ BitVec 64))
(declare-const |depth| (_ BitVec 64))
(declare-const |maxDepth| (_ BitVec 64))

; obligation: budgetAdmits_non_vacuity (preconditions of `MathLimits.budgetAdmits(nodes:maxNodes:depth:maxDepth:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))))
(check-sat)
(pop)

; obligation: budgetAdmits_ensures_1 (postcondition `result >= 0` holds on all exit paths)
(push)
(assert (or (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|))) (not (bvsge (_ bv1 64) (_ bv0 64)))) (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (not (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|)))) (not (bvsge (_ bv0 64) (_ bv0 64))))))
(check-sat)
(pop)

; obligation: budgetAdmits_ensures_2 (postcondition `result <= 1` holds on all exit paths)
(push)
(assert (or (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|))) (not (bvsle (_ bv1 64) (_ bv1 64)))) (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (not (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|)))) (not (bvsle (_ bv0 64) (_ bv1 64))))))
(check-sat)
(pop)

; obligation: budgetAdmits_ensures_3 (postcondition `implies(result == 1, nodes < maxNodes && depth <= maxDepth)` holds on all exit paths)
(push)
(assert (or (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|))) (not (=> (= (_ bv1 64) (_ bv1 64)) (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|))))) (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (not (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|)))) (not (=> (= (_ bv0 64) (_ bv1 64)) (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|)))))))
(check-sat)
(pop)

; obligation: budgetAdmits_ensures_4 (postcondition `implies(nodes >= maxNodes || depth > maxDepth, result == 0)` holds on all exit paths)
(push)
(assert (or (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|))) (not (=> (or (bvsge |nodes| |maxNodes|) (bvsgt |depth| |maxDepth|)) (= (_ bv1 64) (_ bv0 64))))) (and (and (and (bvsge |nodes| (_ bv0 64)) (bvsge |maxNodes| (_ bv0 64)) (bvsge |depth| (_ bv0 64)) (bvsge |maxDepth| (_ bv0 64))) (not (and (bvslt |nodes| |maxNodes|) (bvsle |depth| |maxDepth|)))) (not (=> (or (bvsge |nodes| |maxNodes|) (bvsgt |depth| |maxDepth|)) (= (_ bv0 64) (_ bv0 64)))))))
(check-sat)
(pop)
