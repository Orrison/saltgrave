import Lean.Elab.Command
import Saltgrave

/-! Fails unless the main theorems rest only on Lean's three standard axioms. -/

open Lean Saltgrave in
run_cmd
  for name in [``Level.faults_eq_zero_iff, ``Level.beatable_of_accepted, ``Level.Fair.finish,
      ``Level.Fair.no_shortcut, ``corridor_fair] do
    for ax in ← collectAxioms name do
      unless [``propext, ``Classical.choice, ``Quot.sound].contains ax do
        throwError "{name} uses the axiom {ax}"
