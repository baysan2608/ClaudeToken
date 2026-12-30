# Place

**Order 3, after `answer`, `carriers` and `mastery`.** Water can be frozen, walked on, slid on and broken. Cover cracks, breaks and falls on whoever hides
behind it. No new button for either. Three sessions build it side by side from the data agreed here.

Why these two: the pool lies within 7.5 m of the player for 37 to 89 % of a duel and nobody stands in it for more than 2 % of it; a 45 kg boulder stops
dead at the cover wall without a mark (`findings_surroundings.md`, 3 and 7). Everybody who throws ice at water expects a floor of ice.

## Data all three rely on

    ArenaMap.sheets: Array[Dictionary]   {id, pos: Vector3 (its top), r, on_pool: bool, body: id of the frozen puddle or -1,
                                          born, ends: ticks, hurt: 0..1 (melting or cracking, both count up), by: actor id}
    ArenaMap.solids[i]                   gets wear: 0..1 and stage: 0 whole | 1 cracked | 2 stump. `min`, `max` stay what they were when the court was
                                          made; the height that counts now is top(i). arena_signature() reads min and max only.
    events   freeze {id, at, r, on_pool, actor}            feet_frozen {actor, at, secs}
             ice_crack {id, at, k}                         ice_gone {id, at, r, why: "fire" | "weight" | "age" | "round", fell: [actor ids]}
             cover_hit {solid, at, normal, k, wear, stage} cover_break {solid, at, dir (flat), bodies: [ids], hit: [actor ids]}
             cover_mend {}                                 (new round)

As built (30 December, `docs/COMBAT_SPEC.md` 6a is the truth): a sheet has `crack` beside `hurt` (crack: by weight, hurt - crack: melted by fire). A new round builds a new
court, so there is no `ice_gone` "round" and no `cover_mend`. `freeze` may come again with the id of a sheet that lies there (renewed). `ActorState.feet_until` ends the hold.

## A. The rules (rules session; owns game/core, combat, actors, match, tests/sim, COMBAT_SPEC.md, rows PL1 ...)

1. ICE FLOOR. The ice lance (Water, Strike held) freezes the water it passes: over the pool, at most 1.4 m above it, one disc of 1.6 m every 1.2 m of
   its way, each for 0.6 kg out of the lance, so that a full lance leaves up to four, a bridge of five metres; a lance that ends in the pool, in a puddle, or in somebody
   who stands in one freezes it there (a puddle as a whole). At most 6 discs, 9 s each. Everything through the ledgers.
   * One walks on it: ground_height answers the level of the water inside a disc. One slides on it: accelerating 10, stopping 6 instead of 34 and 42, top speed as
     ever, a push from a blow carries 1.4 times as far; for whoever froze it, while Water is chosen, 24 and 28.
   * Whoever stands in the water as it freezes, not in the air, not riding, not evading, is held by the feet for 0.6 s (may guard, strike, use the
     technique, not move or evade), at most once in 5 s.
   * ANSWERS: leave the puddle before the lance comes (it is announced as today); fire thaws a disc in about a second; a stone of 32 kg or more, a heave or a sent wall
     breaks it, and whoever stands on broken ice over the pool falls in, wet, minus 25 Balance. Ice does not conduct: who stands on it is not joined to the pool.
   * `Place`: the verb "freeze" for Strike when the lance, aimed as it is now, would freeze something; the dial says FREEZE.
   * Rivals: Tide and the Warden aim for a wet foe and cross the pool on their own ice; Ember thaws, Mason breaks; nobody with a choice stays in a puddle against Water.
2. COVER BREAKS. Free-standing cover under 2 m (cover wall of the Quarter, the four stumps of the Cistern, tile stacks of the Kiln) bears 900 kg m/s: whole,
   cracked from 40 %, broken at 100 %. Stones, sent walls, lava lying against it and a cyclone count. When it breaks, what stands above 0.5 m falls away from the blow: 14 damage and
   40 Balance for whoever is within 1.6 m on that side, evaded or stopped by a raised wall, and two stones of 45 kg lie there for either side, booked in the ledger.
   At most two pieces a round; whole again in the next. That is the answer to hiding.
   * Rivals throw a heavy stone at cover the foe hides behind and leave cracked cover; the way finding knows the new height.
3. LIMITS. Win rates of the scripted player within 5 points of before on Relaxed and Standard, 35 rounds a rival; elements at most 12 apart; determinism; ledgers; all courts
   can still be crossed (test_path_*); a tick of the simulation at most 5 % dearer. Showcases show_ice and show_ruin.

## B. The look of the ice (water session; owns vfx/ice_floor*.gd and shaders, its lines in vfx_pool.gd, body_views.gd for the puddle that turns to ice)

One sheet, not four coins: discs that touch run into each other, the rim is broken along straight cracks. Frost shoots outwards in 0.25 s with needles at its front, then it is
clear, thick ice, darker over depth, with white cracks, bubbles, a wet sheen of the sky and a lighter rim; 3 cm above the water; over a puddle thin and white-edged with the
paving showing through. The rings of the pool end at it. `hurt` shows as cracks that run (weight) or as a film of water and rounding edges (fire). It breaks into 8 to 12
plates that tilt, dip and thaw; cold mist for a second. Feet that are held wear a collar of ice that bursts. Somebody who slides leaves scratches. 2 draws for all sheets, no new
texture above 0.35 MB, nothing built during play. Sounds from what the repository has (crackle, crack, plate against plate).

## C. The look of the ruins (horizon session; owns the court builder in tools/blender_env, arena_view.gd, vfx/ruin*.gd)

Every piece of free-standing cover in three states out of the builder: whole, cracked (cracks with depth, corners gone, dust in them), stump with a rough broken face. While
whole it costs no draw more than today; one mesh swap a stage. A hit throws chips and dust off the place it struck. Breaking: the upper part tilts away and comes
apart into 5 to 8 pieces of its own stone (WallDebris can carry them), a bank of dust that opens and thins out within 1.5 s, pieces lie at the foot until the round
ends. The rival is never hidden for longer than 0.25 s. Mending happens during the pause between rounds, out of sight or under dust. Mesh at most 0.6 MB a court.

## Proof

Each part: a sheet before and after at the game's camera, in every court, by day, storm and night; A also the tables of balance; the joined game one film of 20 s of a real duel
against Tide with ice and against Mason with a broken wall.
