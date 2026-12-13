; id: clampLimit
; claim: formal contract and trap-freedom proof for MarkdownLimits.clampLimit(_:_:_:)
; expect: sat unsat unsat
(set-logic QF_BV)
(declare-const |value| (_ BitVec 64))
(declare-const |low| (_ BitVec 64))
(declare-const |high| (_ BitVec 64))

; obligation: clampLimit_non_vacuity (preconditions of `MarkdownLimits.clampLimit(_:_:_:)` are satisfiable (non-vacuous))
(push)
(assert (bvsle |low| |high|))
(check-sat)
(pop)

; obligation: clampLimit_ensures_1 (postcondition `result >= low` holds on all exit paths)
(push)
(assert (or (and (and (bvsle |low| |high|) (bvslt |value| |low|)) (not (bvsge |low| |low|))) (and (and (and (bvsle |low| |high|) (not (bvslt |value| |low|))) (bvsgt |value| |high|)) (not (bvsge |high| |low|))) (and (and (and (bvsle |low| |high|) (not (bvslt |value| |low|))) (not (bvsgt |value| |high|))) (not (bvsge |value| |low|)))))
(check-sat)
(pop)

; obligation: clampLimit_ensures_2 (postcondition `result <= high` holds on all exit paths)
(push)
(assert (or (and (and (bvsle |low| |high|) (bvslt |value| |low|)) (not (bvsle |low| |high|))) (and (and (and (bvsle |low| |high|) (not (bvslt |value| |low|))) (bvsgt |value| |high|)) (not (bvsle |high| |high|))) (and (and (and (bvsle |low| |high|) (not (bvslt |value| |low|))) (not (bvsgt |value| |high|))) (not (bvsle |value| |high|)))))
(check-sat)
(pop)
