# Portrait

**Order 2, after `persona`, before `falls`.** Entrances and wins now end on head and shoulders, 1.9 m from the lens, at every duel. At that distance the fighters are the weakest thing in the
picture: people look at a face first, and these look modelled in clay (`pictures/portrait_before.jpg`: Tide's entrance at 2.1 s, the player's win at 2.4 s, enlarged twice).

## Files

MAY CHANGE: tools/blender/* (heads, hair, skin, faces, garments, hems, hands, textures), game/assets/characters/*, game/presentation/anim/fighter_face.gd and what drives blink and gaze, the light of the
staged shots, game/tests/anim/*, game/dev/close_stills.gd; docs/ANIMATION.md, ASSET_MANIFEST.md; rows PO1, PO2 ... in docs/TUNING_LOG.md. In fighter_surface.gdshaderinc leave the block of the waterline alone.
MAY NOT CHANGE: game/core, combat, actors, length and timing of clips.

## Build, in this order, one commit each

1. EYES. Tide's eyes are two bare bulges in her close picture: no white, no iris, no line of lashes; she looks blind. Find out why (a blink at that moment, or the gaze turned so far that the iris is gone) and then:
   nobody blinks while the close picture stands, never in a still one; the gaze stays within what an eye can do, and at the end of an entrance the rival looks at the player, that is into the lens, with both eyes.
   A closed lid has a dark line of lashes at its lower edge and a fold above. An open eye has: iris with a dark ring and depth, pupil, a small highlight where the key light stands, the shade of the upper lid on the
   white, white that is not white, a wet line along the lower lid, lashes as one dark tapered strip.
2. HAIR. The player wears a cap of clay with a sawn edge over the forehead; Tide a helmet with a hard rim. Strands: narrow tapered cards or strips along hairline, temples, nape and crown, of several widths and lengths, some
   crossing, some loose; dark between them; the highlight runs across the strands and breaks up. The line where hair meets skin is uneven and thins out. Nothing crawls in motion with MSAA 2x at the game's own distance.
3. SKIN. No pores, one gloss, one colour today. Pores and fine lines that come in below 3 m; forehead, nose, lips and collarbones shine, cheeks do not; redder cheeks, nose, ears and knuckles, lips of their own colour; the edge of a shadow
   on skin is warm and red, ears let light through. Every win shows a grey blot on the player's right shoulder beside the strap (the shadow of the head?): find it, it must read as shadow on skin or be gone. The fuzz on the player's
   jaw and arms blurs the outline: either stubble in the colour or nothing. His neck is as wide as his jaw: slimmer, with its two cords and the collarbone.
4. CLOTH AT TWO METRES. White splinters stick through Tide's lapels, edges of lapels are jagged where they end. Lapels lie on each other with thickness and a thin line of shade, hems have a seam, weave does not shimmer.
5. HANDS. Fist in the palm: fingers together, thumb folded, nails, no finger inside a wrap or another finger.
6. LIGHT OF THE CLOSE PICTURE. Key from the side of the sun, a soft fill, a rim that parts hair from background; faces are never flat and never half black, in all lights (dusk, morning, storm, night).

## Limits and proof

At most 3,000 triangles more a fighter in the nearest level of detail, none in the others; at most one draw more; textures +3 MB in memory, the pack +2.5 MB; far away nothing is dearer. Validators, camera and animation tests green.
Before and after: entrance at 2.1 s and win at 2.4 s of all five rivals and the player, 1920 px wide, in dusk, storm and night, and three seconds of a fight at the game's own distance (the rival must stay as easy to
read). A fresh reviewer who has not read this names the three things that look least like a person; repair them and ask another one. It is done when the face is no longer the first thing they name.
