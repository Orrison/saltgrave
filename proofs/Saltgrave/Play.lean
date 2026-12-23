import Saltgrave.Sound

/-!
# Fair levels can be beaten

`Run` plays a level by its own rules: cores open the lift door, and the lift pad is behind it.
These theorems are about where the diver can walk. Creatures, air and aim are not part of `Run`.
-/

namespace Saltgrave
namespace Level

theorem Walk.trans {l : Level} {d a b c j k} (h : l.Walk d a b j) (h' : l.Walk d b c k) :
    l.Walk d a c (j + k) := by
  induction h' with
  | here _ => exact h
  | step _ hb hf ih => exact .step ih hb hf

theorem Walk.symm {l : Level} {d a b k} (h : l.Walk d a b k) : l.Walk d b a k := by
  induction h with
  | here h => exact .here h
  | @step b c k hw hb hf ih =>
    have := ((Walk.here hf).step hb.symm hw.floor).trans ih
    rwa [show 0 + 1 + k = k + 1 by omega] at this

theorem Reach.symm {l : Level} {d a b} : l.Reach d a b → l.Reach d b a
  | ⟨k, h⟩ => ⟨k, h.symm⟩

theorem Reach.trans {l : Level} {d a b c} : l.Reach d a b → l.Reach d b c → l.Reach d a c
  | ⟨_, h⟩, ⟨_, h'⟩ => ⟨_, h.trans h'⟩

/-- The run `trail` can go on from its newest cell to `b`; `more` is the way there. -/
def GoesTo (l : Level) (trail : List Nat) (b : Nat) : Prop :=
  ∃ more rest, l.Run (more ++ trail) ∧ more ++ trail = b :: rest

theorem AllCores.more {l : Level} {trail : List Nat} (h : l.AllCores trail) (more : List Nat) :
    l.AllCores (more ++ trail) :=
  fun c hc hk => List.mem_append_right _ (h c hc hk)

/-- A diver can take any walk, if its door is shut or they hold every core. -/
theorem Run.follow {l : Level} {d : Bool} {a b k : Nat} {t : List Nat} (hr : l.Run (a :: t))
    (hd : d = true → l.AllCores (a :: t)) (hw : l.Walk d a b k) : l.GoesTo (a :: t) b := by
  induction hw with
  | here _ => exact ⟨[], t, hr, rfl⟩
  | @step b c k _ hb hf ih =>
    obtain ⟨more, rest, hr', e⟩ := ih
    refine ⟨c :: more, more ++ a :: t, ?_, rfl⟩
    have hall : d = true → l.AllCores (b :: rest) := fun h => e ▸ (hd h).more more
    rw [List.cons_append, e]
    exact .move (e ▸ hr') hb hf.1 (hf.2.imp id fun h => ⟨h.2, hall h.1⟩)

/-- Until the diver holds every core, they have only walked where the shut door lets them. -/
theorem Run.shut {l : Level} (h0 : l.wall l.spawn = 0) (hs : l.spawn < l.w * l.h) {t : List Nat}
    (hr : l.Run t) : ∀ a r, t = a :: r → ¬ l.AllCores r → l.Reach false l.spawn a := by
  induction hr with
  | start => intro a r e _; cases e; exact ⟨0, .here ⟨hs, .inl h0⟩⟩
  | @move a b trail _ hb hlt hf ih =>
    intro x r e hn
    cases e
    obtain ⟨k, hk⟩ := ih a trail rfl fun h => hn (h.more [a])
    exact ⟨_, hk.step hb ⟨hlt, .inl (hf.resolve_right fun h => hn h.2)⟩⟩

/-- Wherever they are, the diver can walk from the start to there with the door open. -/
theorem Run.reach {l : Level} (h0 : l.wall l.spawn = 0) (hs : l.spawn < l.w * l.h) {t : List Nat}
    (hr : l.Run t) : ∀ a r, t = a :: r → l.Reach true l.spawn a := by
  induction hr with
  | start => intro a r e; cases e; exact ⟨0, .here ⟨hs, .inl h0⟩⟩
  | move _ hb hlt hf ih =>
    intro x r e
    cases e
    obtain ⟨k, hk⟩ := ih _ _ rfl
    exact ⟨_, hk.step hb ⟨hlt, hf.imp id fun h => ⟨rfl, h.1⟩⟩⟩

/-- From any point of a run, the diver can go on to collect every core of a list. -/
theorem Fair.collect {l : Level} (hl : l.Fair) (cs : List Cache) (hcs : ∀ c ∈ cs, c ∈ l.caches) :
    ∀ {t}, l.Run t → ∃ more, l.Run (more ++ t) ∧
      (l.AllCores (more ++ t) ∨ ∀ c ∈ cs, c.kind = .core → c.cell ∈ more ++ t) := by
  induction cs with
  | nil => intro t hr; exact ⟨[], hr, .inr (by simp)⟩
  | cons c cs ih =>
    intro t hr
    obtain ⟨more, hr', h⟩ := ih (fun x hx => hcs x (List.mem_cons_of_mem _ hx)) hr
    rcases h with h | h
    · exact ⟨more, hr', .inl h⟩
    by_cases hall : l.AllCores (more ++ t)
    · exact ⟨more, hr', .inl hall⟩
    generalize hu : more ++ t = u at *
    match u, hr' with
    | [], hr' => cases hr'
    | a :: r, hr' =>
      have ha := hr'.shut hl.spawnFloor hl.inside.1 a r rfl
        fun x => hall (x.more [a])
      obtain ⟨k, hk⟩ := ha.symm.trans (hl.caches c (hcs c List.mem_cons_self)).reach
      obtain ⟨more', rest, hr'', e⟩ := hr'.follow (by simp) hk
      refine ⟨more' ++ more, by rw [List.append_assoc, hu]; exact hr'', .inr ?_⟩
      intro x hx hxk
      rw [List.append_assoc, hu]
      rcases List.mem_cons.1 hx with rfl | hx
      · rw [e]; exact List.mem_cons_self
      · exact List.mem_append_right _ (h x hx hxk)

/-- **A fair level can always be finished.** Whatever the diver has done so far, they can go on to
collect every core and step onto the lift pad. -/
theorem Fair.finish {l : Level} (hl : l.Fair) {t : List Nat} (hr : l.Run t) :
    ∃ more rest, l.Run (more ++ t) ∧ more ++ t = l.pad :: rest ∧ l.AllCores rest := by
  obtain ⟨more, hr', h⟩ := hl.collect l.caches (fun _ h => h) hr
  have hall : l.AllCores (more ++ t) := h.elim id id
  generalize hu : more ++ t = u at *
  match u, hr' with
  | [], hr' => cases hr'
  | a :: r, hr' =>
    obtain ⟨k, hk⟩ := (hr'.reach hl.spawnFloor hl.inside.1 a r rfl).symm.trans hl.exit
    obtain ⟨more', rest, hr'', e⟩ := hr'.follow (fun _ => hall) hk
    refine ⟨more' ++ more, rest, by rw [List.append_assoc, hu]; exact hr'',
      by rw [List.append_assoc, hu]; exact e, fun c hc hk => ?_⟩
    have := (hall.more more') c hc hk
    rw [e] at this
    refine (List.mem_cons.1 this).resolve_left fun h => hl.gate ?_
    exact h ▸ (hl.caches c hc).reach

/-- **No one gets out early.** A diver on the lift pad has already been to every core. -/
theorem Fair.no_shortcut {l : Level} (hl : l.Fair) {t : List Nat} (hr : l.Run (l.pad :: t)) :
    l.AllCores t :=
  Decidable.byContradiction (dec := Classical.propDecidable _) fun h =>
    hl.gate (hr.shut hl.spawnFloor hl.inside.1 _ _ rfl h)

/-- **If the checker accepts a level, it can be beaten.** -/
theorem beatable_of_accepted {l : Level} (h : l.faults = 0) :
    ∃ t, l.Run (l.pad :: t) ∧ l.AllCores t := by
  obtain ⟨more, rest, hr, e, ha⟩ := (fair_of_accepted h).finish .start
  exact ⟨rest, e ▸ hr, ha⟩

end Level
end Saltgrave
