# Falls

**Order 3, beside `portrait`** (which rebuilds fighter.glb: so no new clips here, no Blender). A body that is struck behaves like a body: it folds round the blow, arms and head come after, heel, hip and shoulder reach the floor one
after another, it slides on wet paving and comes to rest against a kerb, and no two falls are alike. Today every fall is one of two clips, turned to the blow.

## Files

MAY CHANGE: game/presentation/anim/* (new `body_fall.gd`), fighter_view.gd, hit_reactor.gd, stance_reaction.gd, fall_room.gd; game/tests/anim/*;
docs/ANIMATION*.md; rows FA1, FA2 ... in docs/TUNING_LOG.md. For sounds and dust of what touches the floor: single lines in fx_director.gd that react to a new signal.
MAY NOT CHANGE: game/core, combat, actors. The rules keep the capsule, its way and its times (1.1 s on the floor, then the rise); the picture lives inside them.

## Build

1. THE BODY. About 14 points (head, neck, chest, hips, shoulders, elbows, hands, knees, feet) with their masses, joined by bones that keep their length, with limits (knees and elbows bend one
   way, the head stays on the trunk, a thigh does not pass through the belly), stepped at 60 Hz with a few iterations, in plain GDScript, no physics server. MUSCLES pull every point towards the pose of the
   clip that plays today: full before the blow, 15 to 25 % right after it, rising again as he braces for the floor (hands and forearms first), nearly none after a knockout. So the clip gives the
   intention and the body gives the weight. The blow itself is a push at the place and in the direction where it struck: a stone at the chest folds him, a low lash takes the feet away, a cyclone turns him, a wall shoves the whole
   front, a bolt makes him stiff first and slack 0.15 s later.
   The floor is ArenaMap.ground_height plus rubble that lies (WallDebris) if that is cheap; solids push out; water carries and slows. Friction: dry stone, wet stone, ice, metal.
   The hips stay within 0.35 m of the capsule on the ground plane, without a visible rubber band.
2. THE RISE. Whoever lies takes the way up that fits how he lies (back, front, each side): the clip is entered where it matches best, over at most 0.25 s, without a jump
   (no point moves more than 3 cm a frame beyond what it moved before). At the end feet and capsule are where they are today, to the tick.
3. BLOWS THAT DO NOT THROW. The same solver with firm muscles for 0.3 s on trunk, arms and head: a hit on the left shoulder turns that shoulder, the head comes 2 frames later. It replaces springs where it is better, not beside them.
4. THE KNOCKOUT. The last blow of a duel leaves him to his weight. In the slow picture of the finish nothing shakes, sinks in or slides on.
5. WALL, LEDGE, POOL. The back against a wall: the head nods back, he slides down it. Over the edge of the terrace: he falls the 0.6 m. Into the pool: arms spread, he sinks to the hip and comes up.

## Limits and proof

At most 150 µs a frame for a body that falls (bench.gd), nothing for one that stands. No limb more than 2 cm inside floor or wall, no bone longer by more than 1 %, no joint bent the wrong way, in
2000 falls with random blows at random places of all courts (a test). The same tick gives the same fall. Quality 0 keeps the clips.
Film pairs, today and new, the same blow, from the side and from the game's lens at 60 pictures a second: stone 20 kg at the chest, 45 kg at the hip from the left, lash, blaze, bolt, cyclone, sent wall, off the terrace, against the wall, into the pool, knockout.
A fresh reviewer sees the ten pairs without being told which is which: it ships if the new one is better in at least eight, and none is worse. If a case stays worse, keep today's clip there.
