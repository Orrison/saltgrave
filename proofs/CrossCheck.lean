import Saltgrave.Checker

/-!
Reads the levels `dump/dump.blood` prints and compares what the game's checker said about each
with the Lean checker: all the fault bits, the step counts to every cell with the lift door shut
and open, and which cells are exposed. Exits with 1 when any level differs, or when some rule was
never broken, since the run would then say nothing about it.
-/

open Saltgrave

def mobKind : Nat → Except String MobKind
  | 0 => pure .husk | 1 => pure .wisp | 2 => pure .clutch | 3 => pure .warden | 4 => pure .falseCore
  | 5 => pure .leech | 6 => pure .maw | 7 => pure .choir | 8 => pure .mite
  | n => throw s!"creature kind {n}"

def itemKind : Nat → Except String ItemKind
  | 0 => pure .flares | 1 => pure .tank | 2 => pure .core | 3 => pure .beacon
  | n => throw s!"pickup kind {n}"

def nat (s : String) : Except String Nat :=
  match s.toNat? with
  | some n => pure n
  | none => throw s!"not a number: {s}"

def int (s : String) : Except String Int :=
  match s.toInt? with
  | some n => pure n
  | none => throw s!"not a number: {s}"

partial def placed (l : Level) : List String → Except String Level
  | [] => pure { l with lairs := l.lairs.reverse, caches := l.caches.reverse }
  | "m" :: k :: c :: hp :: rest => do
    placed { l with lairs := ⟨← mobKind (← nat k), ← nat c, ← int hp⟩ :: l.lairs } rest
  | "i" :: k :: c :: rest => do
    placed { l with caches := ⟨← itemKind (← nat k), ← nat c⟩ :: l.caches } rest
  | s :: _ => throw s!"unexpected field {s}"

/-- A level, where it came from, and Blood's faults and sums. -/
def parse (line : String) : Except String (String × Level × List Nat) := do
  match (line.trimAscii.toString.splitOn " ") with
  | source :: rest =>
    let ns ← (rest.take 13).mapM nat
    match ns, rest.drop 13 with
    | [w, h, spawn, door, pad, x0, y0, x1, y1, faults, shut, opened, seen], cells :: things =>
      if !cells.startsWith "c" then throw "no cells"
      let cells := (cells.toList.drop 1).toArray.map fun c => c.toNat - '0'.toNat
      let l ← placed ⟨w, h, cells, spawn, door, pad, x0, y0, x1, y1, [], []⟩ things
      pure (source, l, [faults, shut, opened, seen])
    | _, _ => throw "wrong number of fields"
  | [] => throw "empty line"

def stepSum (out : Level.Counts) : Nat :=
  (List.range out.size).foldl (init := 0) fun sum i =>
    match out.getD i none with
    | some k => sum + (i + 1) * (i + 1) * (k + 1)
    | none => sum

def leanAnswers (l : Level) : List Nat :=
  let faults := l.faults
  if faults = faultShape then [faults, 0, 0, 0] else
  [faults, stepSum (l.steps l.spawn false), stepSum (l.steps l.spawn true),
    (List.range l.cells.size).foldl (init := 0) fun sum i =>
      if l.exposed i then sum + (i + 1) * (i + 1) else sum]

structure Tally where
  source : String
  levels : Nat := 0
  accepted : Nat := 0
  differ : Nat := 0

def ruleNames : List (String × Nat) :=
  [("shape", faultShape), ("border", faultBorder), ("spawn", faultSpawn), ("lift", faultLift),
   ("core", faultCore), ("exit", faultExit), ("gate", faultGate), ("safe", faultSafe),
   ("place", faultPlace), ("supply", faultSupply), ("lift room", faultLiftRoom)]

def main : IO UInt32 := do
  let stdin ← IO.getStdin
  let mut tallies : Array Tally := #[]
  let mut broken : Array Nat := Array.replicate ruleNames.length 0
  let mut n : Nat := 0
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    n := n + 1
    match parse line with
    | .error e =>
      IO.eprintln s!"line {n}: {e}"
      return 1
    | .ok (source, l, blood) =>
      let lean := leanAnswers l
      if lean ≠ blood then
        IO.println s!"line {n} ({source}): Blood says {blood}, Lean says {lean}"
      let i := (tallies.findIdx? (·.source = source)).getD tallies.size
      if i = tallies.size then tallies := tallies.push { source }
      tallies := tallies.modify i fun t => { t with
        levels := t.levels + 1
        accepted := t.accepted + if lean.head? = some 0 then 1 else 0
        differ := t.differ + if lean = blood then 0 else 1 }
      for ((_, bit), j) in ruleNames.zipIdx do
        if (lean.headD 0) &&& bit ≠ 0 then broken := broken.modify j (· + 1)
  for t in tallies do
    IO.println s!"{t.source}: {t.levels} levels, {t.accepted} accepted, {t.differ} differ"
  IO.println ("Levels breaking each rule: " ++ ", ".intercalate
    (ruleNames.zipIdx.map fun ((name, _), j) => s!"{name} {broken.getD j 0}"))
  let differ : Nat := tallies.foldl (init := 0) fun sum t => sum + t.differ
  IO.println s!"{n} levels checked by both, {differ} differ"
  if n = 0 ∨ differ ≠ 0 then return 1
  if broken.contains 0 then
    IO.println "A rule was never broken: check more levels."
    return 1
  return 0
