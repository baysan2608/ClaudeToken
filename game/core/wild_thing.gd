class_name WildThing
extends RefCounted
## Something that stands, falls, flies or lies about beyond the walls (WildMap, Wild): a tree, a boulder, a block of a ruin, or a tooth of
## rock a great form left behind. For the rules it is an upright cylinder of radius r and height h; `turn` says how it lies for the eye.

enum K { TREE, BOULDER, BLOCK, TOOTH }
enum S { STANDS, TIPS, FLIES, WHIRLS, LIES, GONE }      # tips: a tree going over on its foot; whirls: carried round by a storm

var id := 0
var kind := K.TREE
var variant := 0                 # which model of its kind
var state := S.STANDS
var pos := Vector3.ZERO          # the middle of its foot; of what flies, and of a tree that lies: its own middle
var turn := Basis.IDENTITY       # without the scale
var size := 1.0                  # scale of the model
var r := 0.4                     # m
var h := 8.0                     # m
var mass := 400.0                # kg, only for how hard it is to move
var hp := 100.0                  # kg m/s it still bears
var vel := Vector3.ZERO
var spin := Vector3.ZERO         # rad/s, about the axis it points along
var fire := 0.0                  # s it still burns
var burnt := 0.0                 # 0 .. 1: leaves gone, bark black
var by := -1                     # whose doing it is that it moves
var born := 0                    # tick a tooth broke out of the ground
var rests_on: Array[int] = []    # blocks: those under it. With one of them it comes down
var chunk := Vector2i.ZERO       # where it came from
var since := 0                   # tick of its last change of state
var struck := {}                 # actor id -> true, on this flight
var lean := 0.0                  # rad a tipping tree has gone ...
var rate := 0.0                  # ... rad/s; of what whirls: round the storm
var ring := 0.0                  # m from the middle of the storm
var angle := 0.0
var top := 0.0                   # m up to which the storm takes it


func middle() -> Vector3:
	match state:
		S.STANDS, S.TIPS:
			return pos + turn.y * h * 0.5
		S.LIES:
			return pos if kind == K.TREE else pos + Vector3(0, h * 0.5, 0)
	return pos


## Where its model stands: the origin is the middle of its foot.
func xform() -> Transform3D:
	return Transform3D(turn.scaled(Vector3.ONE * size), middle() - turn.y * h * 0.5)


func still() -> bool:
	return state == S.STANDS or state == S.LIES


## Does it stop what comes against it?
func solid() -> bool:
	return state == S.STANDS or (state == S.LIES and kind != K.TREE)
