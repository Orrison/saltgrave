/-!
# The level checker

A port of `Level.faults` in `level.blood` and what it calls, with `burn_cost` and `MITES` from
`depth.blood`. Names follow the Blood source. `crosscheck` compares the two on generated levels.

Two things differ. Blood's sized integers become `Nat` and `Int`, which cannot overflow, where
Blood would stop the program. The search keeps its queue as two lists, `front` and `back`, and
visits cells in the same order as Blood's.
-/

namespace Saltgrave

/-- The steps every creature must be from the diver, walking. -/
def safeSteps : Nat := 8
/-- The straight-line distance every creature must be from the diver, walls or not. -/
def safeGap : Nat := 7
/-- The distance within which a creature must be out of the diver's sight. -/
def safeSight : Nat := 16
def startFlares : Int := 8
def bundleFlares : Int := 5
def maxSide : Nat := 64
/-- The wall value of the lift door: `TEX_LIFT + 1`. -/
def liftWall : Nat := 5

def faultShape : Nat := 1
def faultBorder : Nat := 2
def faultSpawn : Nat := 4
def faultLift : Nat := 8
def faultCore : Nat := 16
def faultExit : Nat := 32
def faultGate : Nat := 64
def faultSafe : Nat := 128
def faultPlace : Nat := 256
def faultSupply : Nat := 512
def faultLiftRoom : Nat := 1024

inductive MobKind
  | husk | wisp | clutch | warden | falseCore | leech | maw | choir | mite
  deriving DecidableEq, Repr

inductive ItemKind
  | flares | tank | core | beacon
  deriving DecidableEq, Repr

/-- A creature where a level starts it. -/
structure Lair where
  kind : MobKind
  cell : Nat
  hp : Int

/-- A pickup where a level puts it. -/
structure Cache where
  kind : ItemKind
  cell : Nat

/-- A level. Cell `i` is in column `i % w` and row `i / w`; its value is 0 for open floor. -/
structure Level where
  w : Nat
  h : Nat
  cells : Array Nat
  spawn : Nat
  door : Nat
  pad : Nat
  roomX0 : Nat
  roomY0 : Nat
  roomX1 : Nat
  roomY1 : Nat
  lairs : List Lair
  caches : List Cache

def mites : Int := 3

/-- The flares it takes to be rid of a creature and of anything that comes out of it. -/
def burnCost (m : Lair) : Int :=
  if m.kind = .clutch then m.hp + mites else m.hp

namespace Level

/-- The wall value of a cell; rock outside the grid. -/
def wall (l : Level) (c : Nat) : Nat := l.cells.getD c 1

/-- `Level.open` in Blood. -/
def isOpen (l : Level) (c : Nat) (doorOpen : Bool) : Bool :=
  l.wall c == 0 || (doorOpen && c == l.door)

/-- The cells left, right, above and below `c`, where the grid has them. -/
def nexts (l : Level) (c : Nat) : List Nat :=
  (if 0 < c % l.w then [c - 1] else []) ++
  (if c % l.w + 1 < l.w then [c + 1] else []) ++
  (if 0 < c / l.w then [c - l.w] else []) ++
  (if c / l.w + 1 < l.h then [c + l.w] else [])

/-- Step counts by cell; `none` is Blood's `FAR`. -/
abbrev Counts := Array (Option Nat)

/-- Gives every open, uncounted cell of a list the count `k` and queues it. -/
def visit (l : Level) (doorOpen : Bool) (k : Nat) : List Nat → Counts × List Nat → Counts × List Nat
  | [], s => s
  | c :: cs, (out, back) =>
    if l.isOpen c doorOpen ∧ out[c]? = some none then
      visit l doorOpen k cs (out.setIfInBounds c (some k), c :: back)
    else visit l doorOpen k cs (out, back)

/-- The breadth-first loop. `fuel` bounds the rounds; `steps` gives it enough to finish. -/
def search (l : Level) (doorOpen : Bool) : Nat → Counts → List Nat → List Nat → Counts
  | 0, out, _, _ => out
  | fuel + 1, out, c :: front, back =>
    let s := visit l doorOpen ((out.getD c none).getD 0 + 1) (l.nexts c) (out, back)
    search l doorOpen fuel s.1 front s.2
  | _ + 1, out, [], [] => out
  | fuel + 1, out, [], b :: back => search l doorOpen fuel out (b :: back).reverse []

/-- The fewest steps along open floor from `start` to each cell. -/
def steps (l : Level) (start : Nat) (doorOpen : Bool) : Counts :=
  let n := l.cells.size
  let out : Counts := Array.replicate n none
  if n ≤ start ∨ l.isOpen start doorOpen = false then out
  else search l doorOpen (3 * n) (out.setIfInBounds start (some 0)) [start] []

def inRoom (l : Level) (c : Nat) : Bool :=
  l.roomX0 ≤ c % l.w && c % l.w ≤ l.roomX1 && l.roomY0 ≤ c / l.w && c / l.w ≤ l.roomY1

def gap (a b : Nat) : Nat := if b < a then a - b else b - a

/-- The squared straight-line distance between the centres of two cells. -/
def dist2 (l : Level) (a b : Nat) : Nat :=
  gap (a % l.w) (b % l.w) * gap (a % l.w) (b % l.w) +
  gap (a / l.w) (b / l.w) * gap (a / l.w) (b / l.w)

/-- How many parts the line between two cells is cut into: eight for each cell it crosses. -/
def parts (l : Level) (a b : Nat) : Nat :=
  8 * max (gap (a % l.w) (b % l.w)) (gap (a / l.w) (b / l.w))

/-- The cell that holds the point `i / parts` of the way along the straight line from the
centre of `a` to the centre of `b`. -/
def sample (l : Level) (a b i : Nat) : Nat :=
  let n := l.parts a b
  ((2 * (a / l.w) + 1) * (n - i) + (2 * (b / l.w) + 1) * i) / (2 * n) * l.w +
  ((2 * (a % l.w) + 1) * (n - i) + (2 * (b % l.w) + 1) * i) / (2 * n)

def exposed (l : Level) (c : Nat) : Bool :=
  if l.dist2 c l.spawn < safeGap * safeGap then true
  else if safeSight * safeSight ≤ l.dist2 c l.spawn then false
  else (List.range' 1 (l.parts c l.spawn - 1)).all fun i => l.wall (l.sample c l.spawn i) == 0

def cores (l : Level) : Nat := l.caches.countP (·.kind = .core)

/-- `bit` when a rule is broken, and nothing otherwise. -/
def flag (broken : Bool) (bit : Nat) : Nat := if broken then bit else 0

/-- The loop over `lairs`: marks the cells they take and collects faults. -/
def placeLairs (l : Level) (shut opened : Counts) : List Lair → Array Bool × Nat → Array Bool × Nat
  | [], s => s
  | m :: ms, (taken, f) =>
    if l.cells.size ≤ m.cell ∨ l.wall m.cell ≠ 0 ∨ taken.getD m.cell false = true ∨
        opened.getD m.cell none = none then
      placeLairs l shut opened ms (taken, f ||| faultPlace)
    else
      placeLairs l shut opened ms (taken.setIfInBounds m.cell true,
        f ||| flag (shut.getD m.cell none).isNone faultLiftRoom |||
        flag (l.inRoom m.cell || (shut.getD m.cell none).any (· < safeSteps) || l.exposed m.cell)
          faultSafe)

/-- The loop over `caches`: marks the cells they take, collects faults and counts flare bundles. -/
def placeCaches (l : Level) (shut opened : Counts) :
    List Cache → Array Bool × Nat × Int → Array Bool × Nat × Int
  | [], s => s
  | c :: cs, (taken, f, bundles) =>
    if l.cells.size ≤ c.cell ∨ l.wall c.cell ≠ 0 ∨ taken.getD c.cell false = true ∨
        opened.getD c.cell none = none ∨ c.kind = .beacon then
      placeCaches l shut opened cs (taken, f ||| faultPlace, bundles)
    else
      placeCaches l shut opened cs (taken.setIfInBounds c.cell true,
        f ||| flag (shut.getD c.cell none).isNone
          (if c.kind = .core then faultCore else faultLiftRoom),
        if c.kind = .flares then bundles + 1 else bundles)

def badShape (l : Level) : Bool :=
  l.w < 3 || l.h < 3 || maxSide < l.w || maxSide < l.h || l.cells.size != l.w * l.h ||
  l.cells.size ≤ l.spawn || l.cells.size ≤ l.door || l.cells.size ≤ l.pad

def openBorder (l : Level) : Bool :=
  (List.range l.w).any (fun x => l.wall x == 0 || l.wall ((l.h - 1) * l.w + x) == 0) ||
  (List.range l.h).any (fun y => l.wall (y * l.w) == 0 || l.wall (y * l.w + l.w - 1) == 0)

/-- The rules this level breaks, as `fault*` bits; 0 when it is fair to play. -/
def faults (l : Level) : Nat :=
  if l.badShape then faultShape else
  let shut := l.steps l.spawn false
  let opened := l.steps l.spawn true
  let f :=
    flag l.openBorder faultBorder |||
    flag (l.wall l.spawn != 0 || !l.inRoom l.spawn) faultSpawn |||
    flag (l.wall l.door != liftWall || l.wall l.pad != 0 || l.pad == l.spawn) faultLift |||
    flag (l.cores == 0) faultCore |||
    flag (opened.getD l.pad none).isNone faultExit |||
    flag (shut.getD l.pad none).isSome faultGate
  let taken := ((Array.replicate l.cells.size false).setIfInBounds l.spawn true).setIfInBounds l.pad true
  let (taken, f) := placeLairs l shut opened l.lairs (taken, f)
  let (_, f, bundles) := placeCaches l shut opened l.caches (taken, f, 0)
  f ||| flag (startFlares + bundles * bundleFlares < (l.lairs.map burnCost).sum) faultSupply

end Level
end Saltgrave
