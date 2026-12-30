# Persona

**Order 2, after body.** With the colours covered one names the rival by the way they move, and the element of the player by the feet. A face
strains when it lifts 45 kg, winces when it is struck and watches the other all the time. Entrances and wins come close enough to see it.

## Files

MAY CHANGE: tools/blender/* (clips, faces, garments), assets_src/*, game/assets/characters/* (made by the scripts only), game/presentation/anim/*, fighter_view.gd,
fighter shaders, game/tests/anim/*, docs/ANIMATION*.md, rows PE1, PE2 ... in docs/TUNING_LOG.md.
MAY NOT CHANGE: game/core, combat, actors (the rules decide where somebody stands and how fast; report what you need), camera_rig.gd before the stream
`camera` is merged (you will be told), vfx/*, fx_director.gd.

## What is wrong today

* `review_body` of 30 December, by somebody who had not seen the plan: "the same strafe step and the same high hands, a few cm lower. Tide's crossing step
  and Ember on the balls of the feet can hardly be told from the old pictures, and the head line changes by only 1 to 3 cm. With the colours covered
  nobody would name the element from the footwork."
* Faces are masks. The lids blink, nothing else moves. In the entrance (frame 3 to 9 of `--autoplay=duel_vane:3 --pulse=0.5`) a face is about
  90 px high on a phone and stares.
* Entrances and wins show a whole figure 5 m away; the best sculpts of the game are never seen.
* `validate_fighter.py` fails one limit on the main line: ember_vest_0<ember_vest_1, 1.97 % comes through in deflect@c.
* The Warden as rival still drops (both soles off, hips jump) 14 times a minute: some are steps in the court floor, some a charge that ends in a release.

## Build

1. FOOTWORK. One way of moving for each element and one accent for each rival, on the legs, hips, trunk and hands together, not only on the height of the head:
   * Earth, Mason: wide, square, the whole sole; he slides the foot along the floor and sets it down hard; shoulders level, no bob; hands low and open.
   * Water, Tide: the feet cross in front and behind, the hips turn with them, the weight never stops between two steps; hands trail behind the turn.
   * Fire, Ember: on the balls of the feet, short steps in pairs, a small bounce of 2 to 3 cm in the rhythm of a boxer, elbows in, chin down.
   * Air, Vane: turned edge on, walks a circle, toe first, the rear foot draws an arc; arms wide and light; almost no weight.
   * The Warden: all four in turn, slower than anybody, never a wasted step.
   Strafe left and right, forward and back at fighting distance, starting and stopping, and the turn on the spot. The player's own feet follow the
   element that is chosen; changing it takes 0.25 s and no pop. Planted soles hold in at least 99.5 % of frames (flow.gd), the speed of the
   simulation is kept exactly, no foot slides more than today (rooted, slide: see test_flow.gd).
   Proof: silhouettes in black, side by side, 12 frames of a strafe for each of the five and the four elements; somebody who does not know which is
   which must sort them. Do that with a fresh reviewer and report how many were right.
2. FACES. Five expressions as offsets per vertex of the head (a small texture for each head, or blend shapes if they cost less on the device; decide by numbers):
   strain (lifting, holding a heavy load, a charge), pain (a hit, 0.25 s, with the head's own flinch), breath (mouth open and closing, faster below 35 % health and
   after a run), satisfaction (win; every rival has another one), attention (lids and brows, base state). The eyes look at the rival's chest or at the stone
   that flies at them, turn before the head does, and never leave their lids. Blink with a turn of the head. From the simulation's events only, no new
   rule. At the game's distance it costs nothing: off beyond 6 m and at quality 0. At most 0.4 MB, 10 µs a fighter while on.
3. COME CLOSE (camera_rig.gd, shots "intro" and "win"; only after `camera` is merged). The last 0.6 s of the portrait and of the win go in to the chest: head
   and shoulders fill 45 to 60 % of the height, the eyes on the upper third, the name plate beside the face and never over it, no cloth or hair cut open by the near plane,
   depth of field as it is. Reduced motion: a cut instead of a push. The length of the intro stays.
4. LEFTOVERS. Ember's vest; the Warden's drops; the folds of tunic and trousers that follow the pose (twist left, twist right, bend; two weights from the
   skeleton that blend the strength of existing fold maps) only if it costs no texture memory.

## Limits

Triangles, textures and rig time of a fighter at most 5 % over the main line of 30 December; `validate_fighter.py` says "all limits met"; `tools/scripts/test_all.sh`
green; the pictures of `portraits.gd` must not get worse (compare them). No names of AI models in files.

## Proof

The sheets named above, a side film of a strafe for every rival at 60 Hz (every third frame), faces at 640x720 in the five expressions for all six people,
entrance and win at 1920x888 before and after. Say plainly what still looks wrong.

## Added on 30 December, 06:40 (items 1, 2 and 4 are merged, `camera` too)

* Item 3 may begin; camera_rig.gd is yours alone now. In Vane's entrance the head looks away from the lens: turn body or lens so that every entrance and every
  win shows the face at least from three quarters, eyes included.
* 5. START, STOP, TURN. Clips of their own for setting off (the weight falls first, then the foot goes), for stopping from a run (one braking step, the trunk swings after), for
  turning on the spot (the feet step round: no body that spins on two planted soles) and for a change of direction in a run of more than 100 degrees (plant, sink, push off).
  Earth heavy, Water rounded, Fire quick, Air light. The rules set the speed as ever; the clips hide it. Nothing gets later than today: the first picture after the
  stick moves already shows the weight going. Film at 60 pictures a second from the side and from the game's lens.
* 6. The player who runs towards the lens loses the lower legs at the bottom edge (walk back from 6 m before a wall: legs cut from the second metre on). The whole
  figure stays in the picture, without a new jump: `camera_lab.gd` in no column worse, run_camera_wall_tests.gd green.
* Rig time up to 10 % over a35ab44 is accepted, not more, with all of this.
