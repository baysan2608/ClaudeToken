# Quiet Hour

**Order 4, after `horizon`.** Point 6 of the owner's brief asks for exploration. There is none: every court is only ever seen with somebody hitting you. In the Quiet Hour one walks through the three courts alone, in the light
one likes, and the four elements open what the place hides. It is the calm side of the same rules: nothing here needs a new button.

## Files

NEW: game/match/quiet_hour.gd (the mode), game/core/finds.gd (what counts as found: pure functions on CombatWorld and its events), game/presentation/finds_view.gd, tools/blender_env/finds_parts.py,
game/assets/environment/finds_*.glb, tests/sim/test_finds.gd. MAY CHANGE with few, marked lines: scenarios.gd (three entries `quiet_lab`, `quiet_cistern`, `quiet_kiln`), game.gd, game_activity.gd, camera_rig.gd (only when there is
no rival), progression.gd (what was found), looks.gd (what it gives), voices of the rivals, music and ambience tables; docs; rows QH1, QH2 ... in docs/TUNING_LOG.md. The page in the menu belongs to `menus`: give it
`Finds.count(court) -> Vector2i(found, all)` and the three scenario ids.
MAY NOT CHANGE: rules of combat, duels, the courts' collision.

## Build

1. BEING THERE. No rival, no bars, no clock: stick, elements, technique, strike, evade, pause. The lens sits a little lower and farther out, follows softly, drag looks round; whoever stands still for five seconds gets a slow drift to a
   composed view of the place. Music only as its quietest layer, ambience in front. Any of the four lights.
2. TWELVE FINDS, four a court, one for each element, all with today's rules, none by accident in the first minute, all without a text that explains. Each has a sign one notices from about 6 m (a hollow step, dust that trembles, a draught
   in the leaves, a glint), a riddle of at most eight words on the pause page, a change one sees and hears in the place itself (never a token that floats), and two short lines of text afterwards that tell of those who trained here.
   * Quarter Court. Earth: one slab by the terrace sounds hollow under the feet; lift there and the hole shows a tile with two hands in it. Water: freeze the pool and stand on the clear ice in its middle: the picture on the floor below
     looks up. Fire: draw one bowl cold, carry the heat across the court and light the other with it. Air: ride the updraft on to the high ledge, where somebody carved a seat with a view.
   * Cistern. Stillness (Water): stand on the grate until the pool is calm, four seconds without a ripple: words stand on their head in the vault and can be read in the water only. Fire (current): send a bolt into the water: every lamp
     answers and painted figures light up in the arches. Earth: a heavy stone on each of the two end steps, like a pair of scales, and the sluice between them rises. Air: a cyclone past all four stumps: each hums its own note.
   * Kiln Yard. Fire: one kiln is cold; bring it heat. Earth and Fire: a mould lies in the iron plate; pour lava in, let it set: a cast emblem. Water: a pot glows by the trough; quench it, and the glaze cracks into a map of the three
     courts. Air: wind into the forge, twice: the sparks stand in the air as a bird for a second.
   These are proposals: change one if the place offers something better, keep one for each element and the rule that the place itself changes. What was found stays changed on every later visit.
3. FROM PLACE TO PLACE. Walk up to a gate: a leaf opens, light falls through, two steps, dark for as long as loading needs (at most 1.5 s on this machine), and one stands inside the gate of the next court. Quarter, Cistern, Kiln Yard,
   Quarter. So the three courts become places of one city.
4. SOMEBODY IS THERE. In each court one rival at their own business (Mason on the terrace step, Tide at the edge of the water, Ember by the forge, Vane on the high ledge, the Warden in the Cistern when it storms): idle and stance clips
   that exist, the head turns when one comes near, a line that depends on how the last duel went, and within three metres Strike reads CHALLENGE: they bow, the duel begins there, in this light. Afterwards the Quiet Hour goes on.
   They cannot be hit before that.
5. WHAT IT GIVES. Each court complete: a set of colours for the fighter that belongs to the place. All twelve: a fifth piece for the fighter to wear or a light of its own, whatever looks better in pictures.

## Limits and proof

In a duel not one draw, texture or millisecond more than today; props and textures of the finds load with the mode only; at most 6 draws and 4 MB in memory a court there, the pack at most 2.5 MB larger. All flashes and shakes obey the settings.
A test for every find that does it with real inputs from the spawn, and one that shows that walking and striking about at random for two minutes finds fewer than two a court. Saved, loaded, reset, erased with the rest of the progress. The random player visits.
Film: one find a court, one gate, one challenge, 40 s. A fresh reviewer plays it from pictures only (without this text) and says for each find how he noticed it and what it told him; repair what he did not notice.
