import Saltgrave.Play

/-!
# The rules can be kept

A small level that the checker accepts, so `Fair` is not an empty promise: a corridor with the
diver at one end, then a lamp core, a husk 17 cells away and the lift behind its door.
-/

namespace Saltgrave

def corridor : Level where
  w := 23
  h := 3
  cells := (List.replicate 24 1 ++ List.replicate 19 0 ++ [5, 0] ++ List.replicate 24 1).toArray
  spawn := 24
  door := 43
  pad := 44
  roomX0 := 1
  roomY0 := 1
  roomX1 := 3
  roomY1 := 1
  lairs := [⟨.husk, 41, 3⟩]
  caches := [⟨.core, 30⟩]

theorem corridor_fair : corridor.Fair := Level.fair_of_accepted (by decide +kernel)

end Saltgrave
