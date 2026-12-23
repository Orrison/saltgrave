import Saltgrave.Rules

/-!
# The search is exact

`steps` gives a cell the count `k` exactly when the shortest walk to it takes `k` steps, and gives
it nothing exactly when no walk reaches it.
-/

namespace Saltgrave

theorem Beside.symm {w a b : Nat} (h : Beside w a b) : Beside w b a := by
  unfold Beside at *; omega

/-! ## Cells and coordinates -/

theorem lt_grid {w h c : Nat} (hw : 0 < w) (hc : c / w < h) : c < w * h := by
  rw [Nat.mul_comm]; exact (Nat.div_lt_iff_lt_mul hw).1 hc

theorem row_lt {w h c : Nat} (hc : c < w * h) : c / w < h :=
  Nat.div_lt_of_lt_mul hc

theorem grid_ext {w a b : Nat} (hx : a % w = b % w) (hy : a / w = b / w) : a = b := by
  rw [← Nat.div_add_mod a w, ← Nat.div_add_mod b w, hx, hy]

theorem coords {w c x y : Nat} (hx : x < w) (h : c = y * w + x) : c % w = x ∧ c / w = y := by
  subst h
  have hw : 0 < w := by omega
  constructor
  · rw [Nat.mul_comm, Nat.mul_add_mod, Nat.mod_eq_of_lt hx]
  · rw [Nat.mul_comm, Nat.mul_add_div hw, Nat.div_eq_of_lt hx, Nat.add_zero]

theorem split (c w : Nat) : c = c / w * w + c % w := by
  rw [Nat.mul_comm]; exact (Nat.div_add_mod c w).symm

namespace Level

theorem mem_nexts {l : Level} {a b : Nat} (hw : 0 < l.w) (hb : b < l.w * l.h) :
    b ∈ l.nexts a ↔ Beside l.w a b := by
  have ha' := split a l.w
  have hb' := split b l.w
  have hax := Nat.mod_lt a hw
  have hbx := Nat.mod_lt b hw
  have hby := row_lt hb
  constructor
  · intro h
    simp only [nexts, List.mem_append, List.mem_ite_nil_right, List.mem_singleton] at h
    unfold Beside
    rcases h with ((⟨h, e⟩ | ⟨h, e⟩) | ⟨h, e⟩) | ⟨h, e⟩
    · obtain ⟨p, q⟩ := coords (w := l.w) (c := b) (x := a % l.w - 1) (y := a / l.w) (by omega) (by omega)
      omega
    · obtain ⟨p, q⟩ := coords (w := l.w) (c := b) (x := a % l.w + 1) (y := a / l.w) (by omega) (by omega)
      omega
    · obtain ⟨p, q⟩ := coords (w := l.w) (c := b) (x := a % l.w) (y := a / l.w - 1) hax
        (by rw [Nat.sub_mul]; have := Nat.le_mul_of_pos_left l.w h; omega)
      omega
    · obtain ⟨p, q⟩ := coords (w := l.w) (c := b) (x := a % l.w) (y := a / l.w + 1) hax
        (by rw [Nat.add_mul]; omega)
      omega
  · intro h
    simp only [nexts, List.mem_append, List.mem_ite_nil_right, List.mem_singleton]
    rcases h with ⟨e, h | h⟩ | ⟨e, h | h⟩
    · left; left; right; rw [← e] at hb'; omega
    · left; left; left; rw [← e] at hb'; omega
    · right
      have := Nat.add_mul (a / l.w) 1 l.w
      rw [h] at this; exact ⟨h ▸ hby, by omega⟩
    · left; right
      have := Nat.add_mul (b / l.w) 1 l.w
      rw [h] at this; exact ⟨h ▸ Nat.succ_pos _, by omega⟩

theorem isOpen_iff {l : Level} {d : Bool} {c : Nat} :
    l.isOpen c d = true ↔ (l.wall c = 0 ∨ (d = true ∧ c = l.door)) := by
  simp [isOpen]

/-! ## Walks -/

theorem Walk.floor {l : Level} {d a b k} (h : l.Walk d a b k) : l.Floor d b := by
  cases h <;> assumption

theorem Walk.opened {l : Level} {a b k} (h : l.Walk false a b k) : l.Walk true a b k := by
  have up : ∀ {c}, l.Floor false c → l.Floor true c := by
    intro c hc; simp only [Floor, Bool.false_eq_true, false_and, or_false] at hc
    exact ⟨hc.1, .inl hc.2⟩
  induction h with
  | here h => exact .here (up h)
  | step _ hb hf ih => exact .step ih hb (up hf)

/-! ## The invariant -/

/-- The count of cell `c`, if it has one. -/
def count (out : Counts) (c : Nat) : Option Nat := out.getD c none

theorem count_eq {out : Counts} {c : Nat} : count out c = (out[c]?).getD none := by
  simp [count, Array.getD_eq_getD_getElem?]

theorem count_set {out : Counts} {c v : Nat} {x : Option Nat} (h : c < out.size) :
    count (out.setIfInBounds c x) v = if v = c then x else count out v := by
  rw [count_eq, count_eq, Array.getElem?_setIfInBounds]
  by_cases e : c = v
  · subst e; simp [h]
  · simp [e, Ne.symm e]

/-- What holds between rounds, while the cells in `front` have count `D` and those in `back` have
count `D + 1`. -/
structure Inv (l : Level) (d : Bool) (s : Nat) (out : Counts) (front back : List Nat) (D : Nat) : Prop where
  size : out.size = l.w * l.h
  start : count out s = some 0
  exact : ∀ v k, count out v = some k →
    l.Walk d s v k ∧ (∀ j, l.Walk d s v j → k ≤ j) ∧ k ≤ D + 1
  now : ∀ v ∈ front, count out v = some D
  next : ∀ v, v ∈ back ↔ count out v = some (D + 1)
  /-- Every neighbour of a finished cell has a count. -/
  done : ∀ v k, count out v = some k → k ≤ D → v ∉ front →
    ∀ c, Beside l.w v c → l.Floor d c → count out c ≠ none
  /-- Every cell within `D` steps has a count. -/
  near : ∀ v j, l.Walk d s v j → j ≤ D → count out v ≠ none

/-- Rounds the search still needs, at most. -/
def work (out : Counts) (front back : List Nat) : Nat :=
  3 * out.countP (·.isNone) + 2 * back.length + front.length

theorem visit_inv {l : Level} {d : Bool} {s a D : Nat} {front : List Nat}
    (cs : List Nat) (hcs : ∀ c ∈ cs, c < l.w * l.h → Beside l.w a c) :
    ∀ out back, Inv l d s out (a :: front) back D →
      let r := visit l d (D + 1) cs (out, back)
      Inv l d s r.1 (a :: front) r.2 D ∧
      work r.1 front r.2 ≤ work out front back ∧
      (∀ v, count out v ≠ none → count r.1 v ≠ none) ∧
      (∀ c ∈ cs, l.Floor d c → count r.1 c ≠ none) := by
  induction cs with
  | nil => intro out back hi; exact ⟨hi, Nat.le_refl _, fun _ h => h, by simp⟩
  | cons c cs ih =>
    intro out back hi
    have ih := ih (fun x hx => hcs x (List.mem_cons_of_mem _ hx))
    simp only [visit]
    split
    · rename_i h
      obtain ⟨hopen, hnone⟩ := h
      have hlt : c < out.size := by
        rcases Nat.lt_or_ge c out.size with h | h
        · exact h
        · rw [Array.getElem?_eq_none h] at hnone; cases hnone
      have hcn : count out c = none := by rw [count_eq, hnone]; rfl
      have hfl : l.Floor d c := ⟨hi.size ▸ hlt, isOpen_iff.1 hopen⟩
      have hbes := hcs c List.mem_cons_self hfl.1
      have hset := fun v => count_set (out := out) (c := c) (v := v) (x := some (D + 1)) hlt
      have hmono : ∀ v, count out v ≠ none → count (out.setIfInBounds c (some (D + 1))) v ≠ none := by
        intro v hv; rw [hset]; split <;> simp_all
      have hne : ∀ {v k}, count out v = some k → v ≠ c := by
        intro v k hv e; rw [e, hcn] at hv; cases hv
      have hold : ∀ {v k}, count out v = some k →
          count (out.setIfInBounds c (some (D + 1))) v = some k := by
        intro v k hv; rw [hset, ite_eq_right (hne hv), hv]
      have hwalk : l.Walk d s c (D + 1) :=
        .step (hi.exact a D (hi.now a List.mem_cons_self)).1 hbes hfl
      have hi' : Inv l d s (out.setIfInBounds c (some (D + 1))) (a :: front) (c :: back) D := by
        refine ⟨by simp [hi.size], hold hi.start, ?_, fun v hv => hold (hi.now v hv), ?_, ?_,
          fun v j hw hj => hmono v (hi.near v j hw hj)⟩
        · intro v k hv
          rw [hset] at hv
          split at hv
          · rename_i e; subst e; cases hv
            refine ⟨hwalk, fun j hj => ?_, Nat.le_refl _⟩
            rcases Nat.lt_or_ge D j with h | h
            · exact h
            · exact absurd hcn (hi.near _ j hj h)
          · exact hi.exact v k hv
        · intro v
          rw [List.mem_cons, hset, hi.next]
          by_cases e : v = c <;> simp [e]
        · intro v k hv hk hvf x hx hxf
          rw [hset] at hv
          split at hv
          · cases hv; omega
          · exact hmono x (hi.done v k hv hk hvf x hx hxf)
      obtain ⟨r1, r2, r3, r4⟩ := ih _ _ hi'
      refine ⟨r1, Nat.le_trans r2 ?_, fun v hv => r3 v (hmono v hv), ?_⟩
      · have hget : out[c] = none := by
          rw [Array.getElem?_eq_getElem hlt] at hnone; exact Option.some.inj hnone
        have hpos : 0 < out.countP (·.isNone) :=
          Array.countP_pos_iff.2 ⟨out[c], Array.getElem_mem hlt, by simp [hget]⟩
        simp only [work, List.length_cons, Array.setIfInBounds, hlt, dite_true]
        rw [Array.countP_set hlt]
        simp only [hget, Option.isNone_none, Option.isNone_some, ite_true]
        simp only [Bool.false_eq_true, ite_false]
        omega
      · intro x hx hxf
        rcases List.mem_cons.1 hx with e | hx
        · subst e; apply r3; rw [hset]; simp
        · exact r4 x hx hxf
    · rename_i h
      obtain ⟨r1, r2, r3, r4⟩ := ih _ _ hi
      refine ⟨r1, r2, r3, ?_⟩
      intro x hx hxf
      rcases List.mem_cons.1 hx with e | hx
      · subst e
        apply r3
        intro hn
        apply h
        have hlt : x < out.size := hi.size ▸ hxf.1
        refine ⟨isOpen_iff.2 hxf.2, ?_⟩
        rw [count_eq, Array.getElem?_eq_getElem hlt] at hn
        rw [Array.getElem?_eq_getElem hlt]
        simpa using hn
      · exact r4 x hx hxf

/-- What the search returns: exact counts, and a count for every cell a walk reaches. -/
def Exact (l : Level) (d : Bool) (s : Nat) (out : Counts) : Prop :=
  (∀ v k, count out v = some k → l.Walk d s v k ∧ ∀ j, l.Walk d s v j → k ≤ j) ∧
  (∀ v j, l.Walk d s v j → count out v ≠ none)

theorem Inv.finish {l : Level} {d s out D} (hi : Inv l d s out [] [] D) : Exact l d s out := by
  refine ⟨fun v k hv => ⟨(hi.exact v k hv).1, (hi.exact v k hv).2.1⟩, ?_⟩
  intro v j hw
  induction hw with
  | here _ => rw [hi.start]; simp
  | @step b c k _ hb hf ih =>
    obtain ⟨m, hm⟩ := Option.ne_none_iff_exists'.1 ih
    have hle := (hi.exact b m hm).2.2
    have : m ≤ D := by
      rcases Nat.lt_or_ge D m with h | h
      · have e : m = D + 1 := by omega
        have := (hi.next b).2 (e ▸ hm); cases this
      · exact h
    exact hi.done b m hm this (by simp) c hb hf

theorem search_exact {l : Level} {d : Bool} {s : Nat} (hw : 0 < l.w) :
    ∀ fuel out front back D, Inv l d s out front back D → work out front back ≤ fuel →
      Exact l d s (search l d fuel out front back) := by
  intro fuel
  induction fuel with
  | zero =>
    intro out front back D hi hf
    have hfr : front = [] := List.eq_nil_of_length_eq_zero (by unfold work at hf; omega)
    have hba : back = [] := List.eq_nil_of_length_eq_zero (by unfold work at hf; omega)
    subst hfr hba
    exact hi.finish
  | succ fuel ih =>
    intro out front back D hi hf
    match front, back with
    | [], [] => exact hi.finish
    | [], b :: back =>
      refine ih out (b :: back).reverse [] (D + 1) ?_ (by simp [work] at hf ⊢; omega)
      refine ⟨hi.size, hi.start, ?_, ?_, ?_, ?_, ?_⟩
      · intro v k hv
        have := hi.exact v k hv
        exact ⟨this.1, this.2.1, by omega⟩
      · intro v hv; exact (hi.next v).1 (List.mem_reverse.1 hv)
      · intro v
        constructor
        · intro h; cases h
        · intro h; have := (hi.exact v _ h).2.2; omega
      · intro v k hv hk hvf
        refine hi.done v k hv ?_ (by simp)
        rcases Nat.lt_or_ge D k with h | h
        · exact absurd (List.mem_reverse.2 ((hi.next v).2 ((by omega : k = D + 1) ▸ hv))) hvf
        · exact h
      · intro v j hwalk hj
        cases hwalk with
        | here _ => rw [hi.start]; simp
        | @step u _ k hu hb hf =>
          obtain ⟨m, hm⟩ := Option.ne_none_iff_exists'.1 (hi.near u k hu (by omega))
          have := (hi.exact u m hm).2.1 k hu
          exact hi.done u m hm (by omega) (by simp) v hb hf
    | a :: front, back =>
      have ha := hi.now a List.mem_cons_self
      have hk : (out.getD a none).getD 0 + 1 = D + 1 := by
        have : out.getD a none = some D := ha
        rw [this]; rfl
      simp only [search, hk]
      obtain ⟨r1, r2, _, r4⟩ := visit_inv (l.nexts a) (fun c hc hlt => (mem_nexts hw hlt).1 hc) _ _ hi
      refine ih _ _ _ D ⟨r1.size, r1.start, r1.exact, fun v hv => r1.now v (List.mem_cons_of_mem _ hv),
        r1.next, ?_, r1.near⟩ (Nat.le_trans r2 (by simp [work] at hf ⊢; omega))
      intro v k hv hk hvf c hb hfl
      by_cases e : v = a
      · subst e; exact r4 c ((mem_nexts hw hfl.1).2 hb) hfl
      · exact r1.done v k hv hk (by simp [e, hvf]) c hb hfl

theorem steps_exact {l : Level} {s : Nat} {d : Bool} (hw : 0 < l.w) (hsize : l.cells.size = l.w * l.h) :
    Exact l d s (l.steps s d) := by
  have empty : ∀ v, count (Array.replicate l.cells.size none) v = none := by
    intro v; rw [count_eq, Array.getElem?_replicate]; split <;> rfl
  unfold steps
  dsimp only
  split
  · rename_i h
    refine ⟨fun v k hv => (by rw [empty] at hv; cases hv), ?_⟩
    intro v j hwalk
    exfalso
    have : l.Floor d s := by
      induction hwalk with
      | here h => exact h
      | step _ _ _ ih => exact ih
    rcases h with h | h
    · have := this.1; omega
    · have := isOpen_iff.2 this.2; rw [h] at this; cases this
  · rename_i h
    have hs : s < l.cells.size := by
      rcases Nat.lt_or_ge s l.cells.size with h' | h'
      · exact h'
      · exact absurd (Or.inl h') h
    have hopen : l.isOpen s d = true := by
      cases hc : l.isOpen s d
      · exact absurd (Or.inr hc) h
      · rfl
    have hfl : l.Floor d s := ⟨hsize ▸ hs, isOpen_iff.1 hopen⟩
    have hset := fun v => count_set (out := Array.replicate l.cells.size none) (c := s) (v := v)
      (x := some 0) (by simpa using hs)
    refine search_exact hw _ _ _ _ 0 ⟨by simp [hsize], by rw [hset]; simp, ?_, ?_, ?_, ?_, ?_⟩ ?_
    · intro v k hv
      rw [hset, empty] at hv
      split at hv
      · rename_i e; subst e; cases hv
        exact ⟨.here hfl, fun _ _ => Nat.zero_le _, by omega⟩
      · cases hv
    · intro v hv; rw [List.mem_singleton.1 hv, hset]; simp
    · intro v; rw [hset, empty]; split <;> simp
    · intro v k hv _ hvf
      rw [hset, empty] at hv
      split at hv
      · rename_i e; exact absurd (List.mem_singleton.2 e) hvf
      · cases hv
    · intro v j hwalk hj
      cases hwalk with
      | here _ => rw [hset]; simp
      | step _ _ _ => omega
    · have hs' : s < (Array.replicate l.cells.size (none : Option Nat)).size := by simpa using hs
      simp only [work, Array.setIfInBounds, hs', dite_true]
      rw [Array.countP_set hs']
      simp [Array.countP_replicate]
      omega

/-- A cell has a count exactly when a walk reaches it. -/
theorem steps_isSome {l : Level} {s v : Nat} {d : Bool} (hw : 0 < l.w)
    (hsize : l.cells.size = l.w * l.h) :
    ((l.steps s d).getD v none).isSome = true ↔ l.Reach d s v := by
  have h := steps_exact (s := s) (d := d) hw hsize
  constructor
  · intro hs
    obtain ⟨k, hk⟩ := Option.isSome_iff_exists.1 hs
    exact ⟨k, (h.1 v k hk).1⟩
  · intro ⟨k, hk⟩
    exact Option.isSome_iff_ne_none.2 (h.2 v k hk)

/-- A cell's count is below `n` exactly when some walk to it takes fewer than `n` steps. -/
theorem steps_lt {l : Level} {s v n : Nat} {d : Bool} (hw : 0 < l.w)
    (hsize : l.cells.size = l.w * l.h) :
    ((l.steps s d).getD v none).any (· < n) = true ↔ ∃ k, l.Walk d s v k ∧ k < n := by
  have h := steps_exact (s := s) (d := d) hw hsize
  constructor
  · intro hs
    obtain ⟨k, hk, hlt⟩ := (Option.any_eq_true ..).1 hs
    exact ⟨k, (h.1 v k hk).1, by simpa using hlt⟩
  · intro ⟨k, hk, hlt⟩
    obtain ⟨m, hm⟩ := Option.ne_none_iff_exists'.1 (h.2 v k hk)
    have := (h.1 v m hm).2 k hk
    refine (Option.any_eq_true ..).2 ⟨m, hm, by simp; omega⟩

end Level
end Saltgrave
