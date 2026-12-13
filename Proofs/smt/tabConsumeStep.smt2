; id: tabConsumeStep
; claim: formal contract and trap-freedom proof for MarkdownParser.tabConsumeStep(remaining:toTab:)
; expect: sat unsat unsat unsat
(set-logic QF_BV)
(declare-const |remaining| (_ BitVec 64))
(declare-const |toTab| (_ BitVec 64))

; obligation: tabConsumeStep_non_vacuity (preconditions of `MarkdownParser.tabConsumeStep(remaining:toTab:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvsge |remaining| (_ bv1 64)) (bvsge |toTab| (_ bv1 64)) (bvsle |toTab| (_ bv4 64))))
(check-sat)
(pop)

; obligation: tabConsumeStep_ensures_1 (postcondition `result >= 1` holds on all exit paths)
(push)
(assert (and (and (bvsge |remaining| (_ bv1 64)) (bvsge |toTab| (_ bv1 64)) (bvsle |toTab| (_ bv4 64))) (not (bvsge (ite (bvslt |remaining| |toTab|) |remaining| |toTab|) (_ bv1 64)))))
(check-sat)
(pop)

; obligation: tabConsumeStep_ensures_2 (postcondition `result <= remaining` holds on all exit paths)
(push)
(assert (and (and (bvsge |remaining| (_ bv1 64)) (bvsge |toTab| (_ bv1 64)) (bvsle |toTab| (_ bv4 64))) (not (bvsle (ite (bvslt |remaining| |toTab|) |remaining| |toTab|) |remaining|))))
(check-sat)
(pop)

; obligation: tabConsumeStep_ensures_3 (postcondition `result <= toTab` holds on all exit paths)
(push)
(assert (and (and (bvsge |remaining| (_ bv1 64)) (bvsge |toTab| (_ bv1 64)) (bvsle |toTab| (_ bv4 64))) (not (bvsle (ite (bvslt |remaining| |toTab|) |remaining| |toTab|) |toTab|))))
(check-sat)
(pop)
