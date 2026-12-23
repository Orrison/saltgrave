import Saltgrave.Search

/-!
# The checker is right

`faults_eq_zero_iff`: the checker accepts exactly the levels that keep every rule in `Rules.lean`.
Left to right, a level it accepts is fair. Right to left, it turns no fair level away.
-/

namespace Saltgrave
namespace Level

theorem flag_eq_zero {b : Bool} {bit : Nat} (h : bit ≠ 0) : flag b bit = 0 ↔ b = false := by
  cases b <;> simp [flag, h]

theorem inRoom_iff {l : Level} {c : Nat} : l.inRoom c = true ↔ l.InRoom c := by
  simp [inRoom, InRoom, and_assoc]

theorem exposed_iff {l : Level} {c : Nat} :
    l.exposed c = false ↔ safeGap * safeGap ≤ l.dist2 c l.spawn ∧
      (l.dist2 c l.spawn < safeSight * safeSight →
        ∃ i, 0 < i ∧ i < l.parts c l.spawn ∧ l.wall (l.sample c l.spawn i) ≠ 0) := by
  unfold exposed
  split
  · rename_i h; simp; omega
  · rename_i h
    split
    · rename_i h'; simp; omega
    · rename_i h'
      simp only [List.all_eq_false, List.mem_range'_1, beq_iff_eq]
      constructor
      · rintro ⟨i, hi, hw⟩
        exact ⟨by omega, fun _ => ⟨i, by omega, by omega, hw⟩⟩
      · rintro ⟨_, hs⟩
        obtain ⟨i, h0, h1, hw⟩ := hs (by omega)
        exact ⟨i, by omega, hw⟩

theorem openBorder_iff {l : Level} (hw : 0 < l.w) (hh : 0 < l.h) :
    l.openBorder = false ↔ ∀ c, c < l.w * l.h → l.OnEdge c → l.wall c ≠ 0 := by
  have key : l.openBorder = false ↔
      (∀ x < l.w, l.wall x ≠ 0 ∧ l.wall ((l.h - 1) * l.w + x) ≠ 0) ∧
      (∀ y < l.h, l.wall (y * l.w) ≠ 0 ∧ l.wall (y * l.w + l.w - 1) ≠ 0) := by
    simp [openBorder]
  rw [key]
  constructor
  · rintro ⟨hx, hy⟩ c hc he
    have hs := split c l.w
    have hcx := Nat.mod_lt c hw
    have hcy := row_lt hc
    rcases he with e | e | e | e
    · rw [e] at hs; rw [hs]; exact (hy _ hcy).1
    · have := (hy _ hcy).2
      rwa [show c / l.w * l.w + l.w - 1 = c by omega] at this
    · rw [e] at hs; rw [hs, Nat.zero_mul, Nat.zero_add]; exact (hx _ hcx).1
    · have := (hx _ hcx).2
      rwa [← e, ← hs] at this
  · intro h
    have cell : ∀ x y, x < l.w → y < l.h → (x = 0 ∨ x = l.w - 1 ∨ y = 0 ∨ y = l.h - 1) →
        l.wall (y * l.w + x) ≠ 0 := by
      intro x y hx hy he
      obtain ⟨p, q⟩ := coords hx rfl (y := y)
      refine h _ (lt_grid hw (by rw [q]; exact hy)) ?_
      unfold OnEdge; rw [p, q]; exact he
    refine ⟨fun x hx => ⟨?_, cell x (l.h - 1) hx (by omega) (by simp)⟩, fun y hy => ⟨?_, ?_⟩⟩
    · have := cell x 0 hx hh (by simp); simpa using this
    · exact cell 0 y hw hy (by simp)
    · have := cell (l.w - 1) y (by omega) hy (by simp)
      rwa [show y * l.w + (l.w - 1) = y * l.w + l.w - 1 by omega] at this

/-! ## The loops over creatures and pickups -/

theorem taken_set {t : Array Bool} {c v : Nat} (h : c < t.size) :
    (t.setIfInBounds c true).getD v false = true ↔ v = c ∨ t.getD v false = true := by
  rw [Array.getD_eq_getD_getElem?, Array.getD_eq_getD_getElem?, Array.getElem?_setIfInBounds]
  by_cases e : c = v
  · subst e; simp [h]
  · simp [e, Ne.symm e]

/-- What the lair loop checks of one creature, apart from whether its cell is taken. -/
def LairOk (l : Level) (shut opened : Counts) (m : Lair) : Prop :=
  m.cell < l.cells.size ∧ l.wall m.cell = 0 ∧ opened.getD m.cell none ≠ none ∧
  (shut.getD m.cell none).isNone = false ∧
  (l.inRoom m.cell || (shut.getD m.cell none).any (· < safeSteps) || l.exposed m.cell) = false

theorem placeLairs_iff {l : Level} {shut opened : Counts} (ms : List Lair) :
    ∀ (t : Array Bool) (f : Nat), t.size = l.cells.size →
      let r := placeLairs l shut opened ms (t, f)
      (r.2 = 0 ↔ f = 0 ∧ (∀ m ∈ ms, LairOk l shut opened m ∧ ¬ t.getD m.cell false = true) ∧
        (ms.map (·.cell)).Nodup) ∧
      r.1.size = l.cells.size ∧
      (r.2 = 0 → ∀ v, r.1.getD v false = true ↔ v ∈ ms.map (·.cell) ∨ t.getD v false = true) := by
  induction ms with
  | nil => intro t f ht; simp [placeLairs, ht]
  | cons m ms ih =>
    intro t f ht
    simp only [placeLairs]
    split
    · rename_i h
      obtain ⟨h1, h2, h3⟩ := ih t (f ||| faultPlace) ht
      have hn : ¬ (placeLairs l shut opened ms (t, f ||| faultPlace)).2 = 0 := by
        rw [h1, Nat.or_eq_zero_iff]; simp [faultPlace]
      refine ⟨⟨fun hz => absurd hz hn, ?_⟩, h2, fun hz => absurd hz hn⟩
      rintro ⟨_, hall, _⟩
      obtain ⟨⟨a, b, c, _⟩, d⟩ := hall m List.mem_cons_self
      rcases h with h | h | h | h
      · omega
      · exact absurd b h
      · exact absurd h d
      · exact absurd h c
    · rename_i h
      simp only [not_or, Nat.not_le, Decidable.not_not] at h
      obtain ⟨a, b, c, d⟩ := h
      obtain ⟨h1, h2, h3⟩ := ih (t.setIfInBounds m.cell true)
        (f ||| flag (shut.getD m.cell none).isNone faultLiftRoom |||
          flag (l.inRoom m.cell || (shut.getD m.cell none).any (· < safeSteps) || l.exposed m.cell)
            faultSafe) (by simp [ht])
      have hset := fun v => taken_set (v := v) (ht ▸ a : m.cell < t.size)
      refine ⟨?_, h2, ?_⟩
      · rw [h1, Nat.or_eq_zero_iff, Nat.or_eq_zero_iff, flag_eq_zero (by decide),
          flag_eq_zero (by decide)]
        simp only [hset, not_or, List.map_cons, List.nodup_cons, List.mem_cons, forall_eq_or_imp,
          List.mem_map, not_exists, not_and]
        constructor
        · rintro ⟨⟨⟨hf, hs⟩, hu⟩, hall, hnd⟩
          exact ⟨hf, ⟨⟨⟨a, b, d, hs, hu⟩, c⟩, fun x hx => ⟨(hall x hx).1, (hall x hx).2.2⟩⟩,
            fun x hx => (hall x hx).2.1, hnd⟩
        · rintro ⟨hf, ⟨⟨⟨_, _, _, hs, hu⟩, _⟩, hall⟩, hne, hnd⟩
          exact ⟨⟨⟨hf, hs⟩, hu⟩, fun x hx => ⟨(hall x hx).1, hne x hx, (hall x hx).2⟩, hnd⟩
      · intro hz v
        rw [h3 hz v, hset]
        simp only [List.map_cons, List.mem_cons]
        constructor
        · rintro (h | h | h) <;> simp [h]
        · rintro ((h | h) | h) <;> simp [h]

/-- What the cache loop checks of one pickup, apart from whether its cell is taken. -/
def CacheOk (l : Level) (shut opened : Counts) (c : Cache) : Prop :=
  c.cell < l.cells.size ∧ l.wall c.cell = 0 ∧ opened.getD c.cell none ≠ none ∧
  c.kind ≠ .beacon ∧ (shut.getD c.cell none).isNone = false

theorem placeCaches_iff {l : Level} {shut opened : Counts} (cs : List Cache) :
    ∀ (t : Array Bool) (f : Nat) (n : Int), t.size = l.cells.size →
      let r := placeCaches l shut opened cs (t, f, n)
      (r.2.1 = 0 ↔ f = 0 ∧ (∀ c ∈ cs, CacheOk l shut opened c ∧ ¬ t.getD c.cell false = true) ∧
        (cs.map (·.cell)).Nodup) ∧
      (r.2.1 = 0 → r.2.2 = n + (cs.countP (·.kind = .flares) : Nat)) := by
  induction cs with
  | nil => intro t f n ht; simp [placeCaches]
  | cons m cs ih =>
    intro t f n ht
    simp only [placeCaches]
    split
    · rename_i h
      obtain ⟨h1, h3⟩ := ih t (f ||| faultPlace) n ht
      have hn : ¬ (placeCaches l shut opened cs (t, f ||| faultPlace, n)).2.1 = 0 := by
        rw [h1, Nat.or_eq_zero_iff]; simp [faultPlace]
      refine ⟨⟨fun hz => absurd hz hn, ?_⟩, fun hz => absurd hz hn⟩
      rintro ⟨_, hall, _⟩
      obtain ⟨⟨a, b, c, e, _⟩, d⟩ := hall m List.mem_cons_self
      rcases h with h | h | h | h | h
      · omega
      · exact absurd b h
      · exact absurd h d
      · exact absurd h c
      · exact absurd h e
    · rename_i h
      simp only [not_or, Nat.not_le, Decidable.not_not] at h
      obtain ⟨a, b, c, d, e⟩ := h
      obtain ⟨h1, h3⟩ := ih (t.setIfInBounds m.cell true)
        (f ||| flag (shut.getD m.cell none).isNone
          (if m.kind = .core then faultCore else faultLiftRoom))
        (if m.kind = .flares then n + 1 else n) (by simp [ht])
      have hset := fun v => taken_set (v := v) (ht ▸ a : m.cell < t.size)
      refine ⟨?_, ?_⟩
      · rw [h1, Nat.or_eq_zero_iff, flag_eq_zero (by split <;> decide)]
        simp only [hset, not_or, List.map_cons, List.nodup_cons, List.mem_cons, forall_eq_or_imp,
          List.mem_map, not_exists, not_and]
        constructor
        · rintro ⟨⟨hf, hs⟩, hall, hnd⟩
          exact ⟨hf, ⟨⟨⟨a, b, d, e, hs⟩, c⟩, fun x hx => ⟨(hall x hx).1, (hall x hx).2.2⟩⟩,
            fun x hx => (hall x hx).2.1, hnd⟩
        · rintro ⟨hf, ⟨⟨⟨_, _, _, _, hs⟩, _⟩, hall⟩, hne, hnd⟩
          exact ⟨⟨hf, hs⟩, fun x hx => ⟨(hall x hx).1, hne x hx, (hall x hx).2⟩, hnd⟩
      · intro hz
        rw [h3 hz, List.countP_cons]
        by_cases k : m.kind = .flares <;> simp [k] <;> omega

/-! ## The whole checker -/

theorem badShape_iff {l : Level} : l.badShape = false ↔
    (3 ≤ l.w ∧ l.w ≤ maxSide) ∧ (3 ≤ l.h ∧ l.h ≤ maxSide) ∧ l.cells.size = l.w * l.h ∧
    l.spawn < l.w * l.h ∧ l.door < l.w * l.h ∧ l.pad < l.w * l.h := by
  simp only [badShape, Bool.or_eq_false_iff, decide_eq_false_iff_not, bne_eq_false_iff_eq]
  constructor
  · rintro ⟨⟨⟨⟨⟨⟨⟨a, b⟩, c⟩, d⟩, e⟩, f⟩, g⟩, h⟩
    rw [e] at f g h; omega
  · rintro ⟨a, b, e, c⟩
    rw [e]; omega

theorem lairOk_iff {l : Level} (hw : 0 < l.w) (hsize : l.cells.size = l.w * l.h) {m : Lair} :
    LairOk l (l.steps l.spawn false) (l.steps l.spawn true) m ↔ l.SafeLair m := by
  have hs := steps_isSome (l := l) (s := l.spawn) (v := m.cell) (d := false) hw hsize
  have ho := steps_isSome (l := l) (s := l.spawn) (v := m.cell) (d := true) hw hsize
  have hlt := steps_lt (l := l) (s := l.spawn) (v := m.cell) (d := false) (n := safeSteps) hw hsize
  unfold LairOk
  rw [Bool.or_eq_false_iff, Bool.or_eq_false_iff, exposed_iff, ← Option.isSome_iff_ne_none, ho,
    ← Option.not_isSome, Bool.not_eq_false', hs, ← Bool.not_eq_true, inRoom_iff,
    ← Bool.not_eq_true (Option.any ..), hlt]
  constructor
  · rintro ⟨_, a, _, b, ⟨c, d⟩, e, f⟩
    exact ⟨a, b, c, fun k hk => Nat.le_of_not_lt fun h => d ⟨k, hk, h⟩, e, f⟩
  · rintro ⟨a, ⟨k, b⟩, c, d, e, f⟩
    exact ⟨hsize ▸ b.floor.1, a, ⟨k, b.opened⟩, ⟨k, b⟩,
      ⟨c, fun ⟨j, hj, h⟩ => absurd (d j hj) (by omega)⟩, e, f⟩

theorem cacheOk_iff {l : Level} (hw : 0 < l.w) (hsize : l.cells.size = l.w * l.h) {c : Cache} :
    CacheOk l (l.steps l.spawn false) (l.steps l.spawn true) c ↔ l.GoodCache c := by
  have hs := steps_isSome (l := l) (s := l.spawn) (v := c.cell) (d := false) hw hsize
  have ho := steps_isSome (l := l) (s := l.spawn) (v := c.cell) (d := true) hw hsize
  unfold CacheOk
  rw [← Option.isSome_iff_ne_none, ho, ← Option.not_isSome, Bool.not_eq_false', hs]
  constructor
  · rintro ⟨_, a, _, b, c⟩; exact ⟨a, c, b⟩
  · rintro ⟨a, ⟨k, b⟩, c⟩; exact ⟨hsize ▸ b.floor.1, a, ⟨k, b.opened⟩, c, k, b⟩

/-- **The checker accepts a level exactly when the level is fair.** -/
theorem faults_eq_zero_iff (l : Level) : l.faults = 0 ↔ l.Fair := by
  unfold faults
  by_cases hb : l.badShape = false
  case neg =>
    rw [Bool.not_eq_false] at hb
    simp only [hb, ite_true]
    refine ⟨fun h => absurd h (by decide), fun h => ?_⟩
    have := badShape_iff.2 ⟨h.width, h.height, h.size, h.inside⟩
    rw [hb] at this; cases this
  obtain ⟨hw, hh, hsize, hin⟩ := badShape_iff.1 hb
  have hw0 : 0 < l.w := by omega
  have hh0 : 0 < l.h := by omega
  simp only [hb, Bool.false_eq_true, ite_false]
  generalize hT : ((Array.replicate l.cells.size false).setIfInBounds l.spawn true).setIfInBounds
    l.pad true = T
  have hTs : T.size = l.cells.size := by rw [← hT]; simp
  have hTm : ∀ v, T.getD v false = true ↔ v = l.pad ∨ v = l.spawn := by
    intro v
    rw [← hT, taken_set (by simp [hsize, hin]), taken_set (by simp [hsize, hin])]
    have : (Array.replicate l.cells.size false).getD v false = false := by
      rw [Array.getD_eq_getD_getElem?, Array.getElem?_replicate]; split <;> rfl
    simp [this]
  generalize hF : flag l.openBorder faultBorder ||| _ ||| _ ||| _ ||| _ ||| _ = F
  have hF0 : F = 0 ↔ (∀ c, c < l.w * l.h → l.OnEdge c → l.wall c ≠ 0) ∧
      (l.wall l.spawn = 0 ∧ l.InRoom l.spawn) ∧
      (l.wall l.door = liftWall ∧ l.wall l.pad = 0 ∧ l.pad ≠ l.spawn) ∧
      (∃ c ∈ l.caches, c.kind = .core) ∧
      l.Reach true l.spawn l.pad ∧ ¬ l.Reach false l.spawn l.pad := by
    rw [← hF]
    simp only [Nat.or_eq_zero_iff, and_assoc]
    rw [flag_eq_zero (by decide), flag_eq_zero (by decide), flag_eq_zero (by decide),
      flag_eq_zero (by decide), flag_eq_zero (by decide), flag_eq_zero (by decide),
      openBorder_iff hw0 hh0, ← steps_isSome hw0 hsize, ← steps_isSome hw0 hsize, ← inRoom_iff]
    simp only [Bool.or_eq_false_iff, bne_eq_false_iff_eq, Bool.not_eq_false', beq_eq_false_iff_ne,
      ← Option.not_isSome, Bool.not_eq_true, and_assoc]
    have : l.cores ≠ 0 ↔ ∃ c ∈ l.caches, c.kind = .core := by
      unfold cores
      rw [← Nat.pos_iff_ne_zero, List.countP_pos_iff]; simp
    rw [this]
  obtain ⟨a1, a2, a3⟩ := placeLairs_iff (l := l) (shut := l.steps l.spawn false)
    (opened := l.steps l.spawn true) l.lairs T F hTs
  generalize hR : placeLairs l (l.steps l.spawn false) (l.steps l.spawn true) l.lairs (T, F) = R at *
  obtain ⟨t, f⟩ := R
  obtain ⟨b1, b2⟩ := placeCaches_iff (l := l) (shut := l.steps l.spawn false)
    (opened := l.steps l.spawn true) l.caches t f 0 a2
  generalize placeCaches l (l.steps l.spawn false) (l.steps l.spawn true) l.caches (t, f, 0) = Q at *
  obtain ⟨t', f', n⟩ := Q
  simp only at a1 a2 a3 b1 b2 ⊢
  rw [Nat.or_eq_zero_iff, flag_eq_zero (by decide), decide_eq_false_iff_not, Int.not_lt]
  constructor
  · rintro ⟨hf', hsup⟩
    obtain ⟨hf, hc, hcn⟩ := b1.1 hf'
    obtain ⟨h0, hm, hmn⟩ := a1.1 hf
    obtain ⟨c1, c2, c3, c4, c5, c6⟩ := hF0.1 h0
    rw [b2 hf', Int.zero_add] at hsup
    refine ⟨hw, hh, hsize, hin, c1, c2.1, c2.2, c3.1, c3.2.1, c4, c5, c6, ?_,
      fun m h => (lairOk_iff hw0 hsize).1 (hm m h).1,
      fun c h => (cacheOk_iff hw0 hsize).1 (hc c h).1, hsup⟩
    have hm' : ∀ m ∈ l.lairs, m.cell ≠ l.pad ∧ m.cell ≠ l.spawn := by
      intro m h; have := (hm m h).2; rw [hTm, not_or] at this; exact this
    have hc' : ∀ c ∈ l.caches, c.cell ∉ l.lairs.map (·.cell) ∧ c.cell ≠ l.pad ∧ c.cell ≠ l.spawn := by
      intro c h; have := (hc c h).2; rw [a3 hf, hTm, not_or, not_or] at this; exact this
    simp only [List.nodup_cons, List.mem_cons, List.mem_append, List.mem_map, not_or,
      List.nodup_append]
    refine ⟨⟨Ne.symm c3.2.2, ?_, ?_⟩, ⟨?_, ?_⟩, hmn, hcn, ?_⟩
    · rintro ⟨m, h, e⟩; exact (hm' m h).2 e
    · rintro ⟨c, h, e⟩; exact (hc' c h).2.2 e
    · rintro ⟨m, h, e⟩; exact (hm' m h).1 e
    · rintro ⟨c, h, e⟩; exact (hc' c h).2.1 e
    · rintro x ⟨m, h, e⟩ y ⟨c, hc, e'⟩ heq
      exact (hc' c hc).1 (List.mem_map.2 ⟨m, h, by rw [e, heq, e']⟩)
  · intro h
    have hnd := h.alone
    simp only [List.nodup_cons, List.mem_cons, List.mem_append, List.mem_map, not_or,
      List.nodup_append, not_exists, not_and] at hnd
    obtain ⟨⟨n1, n2, n3⟩, ⟨n4, n5⟩, n6, n7, n8⟩ := hnd
    have hf : f = 0 := a1.2 ⟨hF0.2 ⟨h.closed, ⟨h.spawnFloor, h.spawnRoom⟩,
      ⟨h.doorWall, h.padFloor, Ne.symm n1⟩, h.hasCore, h.exit, h.gate⟩,
      fun m hm => ⟨(lairOk_iff hw0 hsize).2 (h.lairs m hm), by
        rw [hTm, not_or]; exact ⟨n4 m hm, n2 m hm⟩⟩, n6⟩
    have hf' : f' = 0 := b1.2 ⟨hf, fun c hc => ⟨(cacheOk_iff hw0 hsize).2 (h.caches c hc), by
        rw [a3 hf, hTm, not_or, not_or]
        refine ⟨?_, n5 c hc, n3 c hc⟩
        intro hx
        obtain ⟨m, hm, e⟩ := List.mem_map.1 hx
        exact n8 _ ⟨m, hm, rfl⟩ _ ⟨c, hc, rfl⟩ e⟩, n7⟩
    refine ⟨hf', ?_⟩
    rw [b2 hf', Int.zero_add]; exact h.supply

/-- A level the checker accepts keeps every rule. -/
theorem fair_of_accepted {l : Level} (h : l.faults = 0) : l.Fair := (faults_eq_zero_iff l).1 h

end Level
end Saltgrave
