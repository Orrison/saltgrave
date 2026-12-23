import Saltgrave.Checker

/-!
# What a fair level is

These definitions say what the checker is supposed to guarantee, without mentioning how it
works. To trust the proofs, read this file and the statements in `Sound.lean` and `Play.lean`.
-/

namespace Saltgrave

/-- Two cells of a grid `w` wide share an edge. -/
def Beside (w a b : Nat) : Prop :=
  (a / w = b / w ∧ (a % w + 1 = b % w ∨ b % w + 1 = a % w)) ∨
  (a % w = b % w ∧ (a / w + 1 = b / w ∨ b / w + 1 = a / w))

namespace Level

/-- The diver can stand on cell `c`: it is floor, or it is the lift door and the door is open. -/
def Floor (l : Level) (doorOpen : Bool) (c : Nat) : Prop :=
  c < l.w * l.h ∧ (l.wall c = 0 ∨ (doorOpen = true ∧ c = l.door))

/-- `l.Walk doorOpen a b k`: one can walk from `a` to `b` in `k` steps, up, down, left or right. -/
inductive Walk (l : Level) (doorOpen : Bool) (a : Nat) : Nat → Nat → Prop
  | here : l.Floor doorOpen a → Walk l doorOpen a a 0
  | step {b c k} : Walk l doorOpen a b k → Beside l.w b c → l.Floor doorOpen c →
      Walk l doorOpen a c (k + 1)

/-- One can walk from `a` to `b`. -/
def Reach (l : Level) (doorOpen : Bool) (a b : Nat) : Prop := ∃ k, l.Walk doorOpen a b k

/-- Cell `c` is on the outer edge of the grid. -/
def OnEdge (l : Level) (c : Nat) : Prop :=
  c % l.w = 0 ∨ c % l.w = l.w - 1 ∨ c / l.w = 0 ∨ c / l.w = l.h - 1

/-- Cell `c` is in the room the diver starts in. -/
def InRoom (l : Level) (c : Nat) : Prop :=
  (l.roomX0 ≤ c % l.w ∧ c % l.w ≤ l.roomX1) ∧ (l.roomY0 ≤ c / l.w ∧ c / l.w ≤ l.roomY1)

/-- Where creature `m` may start. -/
structure SafeLair (l : Level) (m : Lair) : Prop where
  floor : l.wall m.cell = 0
  /-- The diver can walk to it, so can burn it, with the lift door shut. -/
  reach : l.Reach false l.spawn m.cell
  /-- It is not in the diver's room. -/
  room : ¬ l.InRoom m.cell
  /-- Every walk to it takes at least 8 steps. -/
  far : ∀ k, l.Walk false l.spawn m.cell k → safeSteps ≤ k
  /-- It is at least 7 cells away in a straight line, whatever stands between. -/
  gap : safeGap * safeGap ≤ l.dist2 m.cell l.spawn
  /-- If it is less than 16 cells away, one of the points an eighth of a cell or less apart on
  the straight line to the diver is inside a wall. -/
  hidden : l.dist2 m.cell l.spawn < safeSight * safeSight →
    ∃ i, 0 < i ∧ i < l.parts m.cell l.spawn ∧ l.wall (l.sample m.cell l.spawn i) ≠ 0

/-- Where pickup `c` may lie. -/
structure GoodCache (l : Level) (c : Cache) : Prop where
  floor : l.wall c.cell = 0
  /-- The diver can walk to it with the lift door shut. -/
  reach : l.Reach false l.spawn c.cell
  /-- The game itself puts the beacon on the lift pad. -/
  kind : c.kind ≠ .beacon

/-- The rules every level must keep. -/
structure Fair (l : Level) : Prop where
  width : 3 ≤ l.w ∧ l.w ≤ maxSide
  height : 3 ≤ l.h ∧ l.h ≤ maxSide
  size : l.cells.size = l.w * l.h
  inside : l.spawn < l.w * l.h ∧ l.door < l.w * l.h ∧ l.pad < l.w * l.h
  /-- Walls close the grid off all round. -/
  closed : ∀ c, c < l.w * l.h → l.OnEdge c → l.wall c ≠ 0
  spawnFloor : l.wall l.spawn = 0
  spawnRoom : l.InRoom l.spawn
  doorWall : l.wall l.door = liftWall
  padFloor : l.wall l.pad = 0
  hasCore : ∃ c ∈ l.caches, c.kind = .core
  /-- The lift pad can be reached once the door is open, -/
  exit : l.Reach true l.spawn l.pad
  /-- and not before. -/
  gate : ¬ l.Reach false l.spawn l.pad
  /-- The diver, the lift pad, every creature and every pickup have a cell each. -/
  alone : (l.spawn :: l.pad :: (l.lairs.map (·.cell) ++ l.caches.map (·.cell))).Nodup
  lairs : ∀ m ∈ l.lairs, l.SafeLair m
  caches : ∀ c ∈ l.caches, l.GoodCache c
  /-- The flares the diver starts with and those lying in the level can burn every creature that
  starts in it, and whatever comes out of them, if every flare hits. -/
  supply : (l.lairs.map burnCost).sum ≤
    startFlares + (l.caches.countP (·.kind = .flares) : Nat) * bundleFlares

/-! ## Playing a level -/

/-- The diver has been to every lamp core. `trail` is the cells they have stood on. -/
def AllCores (l : Level) (trail : List Nat) : Prop :=
  ∀ c ∈ l.caches, c.kind = .core → c.cell ∈ trail

/-- The cells a diver can have stood on, newest first. They start at `spawn` and move one cell at
a time over floor; standing on a core picks it up, and the lift door is a wall until they have
been to every core. -/
inductive Run (l : Level) : List Nat → Prop
  | start : Run l [l.spawn]
  | move {a b trail} : Run l (a :: trail) → Beside l.w a b → b < l.w * l.h →
      (l.wall b = 0 ∨ (b = l.door ∧ l.AllCores (a :: trail))) → Run l (b :: a :: trail)

end Level
end Saltgrave
