; id: columnsToNextTabStop
; claim: formal contract and trap-freedom proof for MarkdownParser.columnsToNextTabStop(column:)
; expect: sat unsat unsat unsat unsat unsat unsat unsat
(set-logic QF_BV)
(declare-const |column| (_ BitVec 64))

; obligation: columnsToNextTabStop_non_vacuity (preconditions of `MarkdownParser.columnsToNextTabStop(column:)` are satisfiable (non-vacuous))
(push)
(assert (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))))
(check-sat)
(pop)

; obligation: columnsToNextTabStop_trap-freedom_1 (checked `%` has non-zero divisor and no MIN / -1 overflow)
(push)
(assert (and (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))) (not (and (not (= (_ bv4 64) (_ bv0 64))) (not (and (= |column| #x8000000000000000) (= (_ bv4 64) (bvneg (_ bv1 64)))))))))
(check-sat)
(pop)

; obligation: columnsToNextTabStop_trap-freedom_2 (checked `-` does not overflow)
(push)
(assert (and (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))) (not (= (bvsub ((_ sign_extend 1) (_ bv4 64)) ((_ sign_extend 1) (bvsrem |column| (_ bv4 64)))) ((_ sign_extend 1) ((_ extract 63 0) (bvsub ((_ sign_extend 1) (_ bv4 64)) ((_ sign_extend 1) (bvsrem |column| (_ bv4 64))))))))))
(check-sat)
(pop)

; obligation: columnsToNextTabStop_ensures_1 (postcondition `result >= 1` holds on all exit paths)
(push)
(assert (and (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))) (not (bvsge (bvsub (_ bv4 64) (bvsrem |column| (_ bv4 64))) (_ bv1 64)))))
(check-sat)
(pop)

; obligation: columnsToNextTabStop_ensures_2 (postcondition `result <= 4` holds on all exit paths)
(push)
(assert (and (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))) (not (bvsle (bvsub (_ bv4 64) (bvsrem |column| (_ bv4 64))) (_ bv4 64)))))
(check-sat)
(pop)

; obligation: columnsToNextTabStop_ensures_3 (postcondition `(column + result) % 4 == 0` holds on all exit paths)
(push)
(assert (and (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))) (not (= (bvsrem (bvadd |column| (bvsub (_ bv4 64) (bvsrem |column| (_ bv4 64)))) (_ bv4 64)) (_ bv0 64)))))
(check-sat)
(pop)

; obligation: columnsToNextTabStop_trap-freedom_3 (checked `+` does not overflow)
(push)
(assert (and (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))) (not (= (bvadd ((_ sign_extend 1) |column|) ((_ sign_extend 1) (bvsub (_ bv4 64) (bvsrem |column| (_ bv4 64))))) ((_ sign_extend 1) ((_ extract 63 0) (bvadd ((_ sign_extend 1) |column|) ((_ sign_extend 1) (bvsub (_ bv4 64) (bvsrem |column| (_ bv4 64)))))))))))
(check-sat)
(pop)

; obligation: columnsToNextTabStop_trap-freedom_4 (checked `%` has non-zero divisor and no MIN / -1 overflow)
(push)
(assert (and (and (bvsge |column| (_ bv0 64)) (bvsle |column| (_ bv1000000000 64))) (not (and (not (= (_ bv4 64) (_ bv0 64))) (not (and (= (bvadd |column| (bvsub (_ bv4 64) (bvsrem |column| (_ bv4 64)))) #x8000000000000000) (= (_ bv4 64) (bvneg (_ bv1 64)))))))))
(check-sat)
(pop)
