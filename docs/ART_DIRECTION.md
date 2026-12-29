# Art direction — Fourfold

One page every visual, audio and UI change is judged against.

## Place
**The Quarter Court**: a stone training court cut into the shoulder of a high mesa, above a sea of evening cloud. It was built by
surveyors and water engineers, not monks: dry-laid limestone and dark basalt, stepped cisterns, oxidised-bronze fittings, wind vanes,
canvas awnings. No temples, dragons, pagoda roofs, animal totems or national/tribal costume cues; nothing that recalls an existing franchise.

## Look

**Believable, not busy.** Every picture must pass for a film still of a real place in real light, and a rival must still be found at a glance. Realism comes from four things, in this order: light, material, detail, motion. Noise is not realism: if an even speckle, blotch or stain appears where nothing caused it, it is wrong. Everything stays original and made by scripts in this repository.

**Light**
- One sun (or moon) and one sky, clearly different in colour: warm where the sun reaches, cool where it does not. At dusk sunlit paving lies at about L* 55 to 62 and shaded paving at 29 to 36; the brightest 5 % of the picture starts at L* 74 or higher; no more than about two thirds of the pixels are warm. Morning is the exposure reference.
- Blacks are never crushed: shaded cloth lies at most 25 L* under its lit side, and shadowed walls keep texture.
- Whoever stands in a place is lit by that place: bounce from the floor, fire from a kiln mouth, lamps in the storm fall on people and loose stones as they do on walls.
- Fire falls off. In the Kiln Yard a pool of firelight fades into blue moonlight within 5 to 6 m; an evenly lit night floor is wrong.
- The finished picture goes through one mild colour table per light (saturated colours get denser, not brighter). No other filter, no vignette, no grain, no lens dirt.
- Depth of field only in staged shots (entrance, knockout, win), never while anybody can act.

**Material: each answers light in its own way, at 1 m and at 10 m**
- Skin: soft warm shadow edge, a broken sheen on forehead, nose and shoulders, duller on cheeks. Never oily when dry, never plastic.
- Cloth: a dull edge sheen and folds that a cause explains (belt, armpit, twist). No flat panel larger than a hand on a fighter within 5 m. No mottling on light dyes.
- Hair: strands and a moving highlight; no closed cap edge in the face shot.
- Stone: broken, not drawn. Joints differ in width, depth and fill, some nearly vanish; no even dark outline; chips and ledges are crisp. Pits are rare and clustered. Limestone must not read as granite or terrazzo.
- Bronze: metal, polished where hands and feet go, brown and slightly green elsewhere. It may glint; it may not glare white.
- Water: dark, clear and moving for a reason; foam only where it falls or was just struck; stone beside it is wet.
- Whatever happens leaves a trace: rain wets clothes, floors dust them, fire soots them, a broken wall leaves rubble.

**Detail** sits at eye level, at edges and at the foot of walls. Inside the ring the floor stays calm: over any 1 m patch of sunlit paving at 6 to 18 m the lightness spread grows by no more than 2 L* over the old floor. Small litter in the ring never exceeds what could not be mistaken for a stone to lift.

**Motion** Nothing starts, stops, breaks or disappears within one picture unless it was struck. Cloth and hair arrive late, matter falls, rolls and comes to rest, feet that carry weight do not slide, the court answers a blast.

**Simplified on purpose**
- Shapes and proportions stay clear and slightly heroic; silhouettes and palettes stay separate per rival, and saturated colour stays reserved for the elements.
- Distance is a calm backdrop in one or two values, paler than the court.
- Telegraphs, warnings and the target frame are signs, not matter, and may look like it.
- The far side of the court has less contrast than the near side, so that people win.
- No blood, no wounds, no close-up pores: what cannot be seen at 60 pixels of face height is not made.

**Palette:** limestone `#B9A88C`, basalt `#3D3F44`, bronze `#7A6A45` with verdigris `#5F8A7C`, canvas `#D8CDB4`, indigo `#2A3450`, madder `#8C3B2A`. Element accents: earth `#C08A4A`, water `#4FA3C7`, fire `#F0742B` (lightning `#BFD4FF`), air `#BFD9CC`.

**Value order in combat:** 1 hazards and telegraphs, 2 fighters, 3 matter to use, 4 arena, 5 backdrop. The rule "A rival must be found at a glance" below stands unchanged and overrules everything here.

**How it is judged:** the same moment before and after, by the game's own camera at phone size first and close up second. A change that is only better close up is not worth its cost.

**Budget:** draw calls, primitives and the 160 MB texture total stay as in the table below. The character share rises from 24 to 28 MB, for a second body and a detail map.

## Characters
Adult athletes, about 7.5 heads, clear martial silhouette from 12 m away on a phone. Layered practical clothing: asymmetric wrap jacket,
broad sash with two tails, tapered trousers, wrapped forearms and shins, split-sole shoes. Player indigo/ochre, rivals each own a
silhouette and palette (outfit parts, not just recolours).

**A rival must be found at a glance.** At 8 m the upper body is at least 12 L* lighter or darker than the 30 pixels on either side of it, in every court
and light the rival fights in, on average over the places they stand in. Three means, no drawn outline: the palette (`Rivals`), the court behind them
(`ArenaView.LOOKS`), and light from behind (`FighterView.LIT`, `LIT_RIVAL`: moon in the Kiln Yard, lamps in the storm, evening sky at dusk) that grows
from 6 to 14 m, so close-ups stay natural. A single place may be closer, but not below 8 L* unless half of the body is 12 L* clear (Mason's pale mantle over
his dark apron averages out to wall and is still plain to see). Measure with `dev/duel_stills.gd --read`; it prints the worst place beside the mean. The palettes must also stay apart from every outfit of
the player (`tests/ui/test_comfort.gd`).

## Motion
Weight first: anticipation, contact, follow-through, settle. Feet stay planted, hips lead, cloth and hair arrive late. Input response is
never delayed for animation; the pose may lag, the simulation may not.

## Effects
Matter before light: a lava wave is a thick glowing fluid with a crust, not an orange glow. Every effect has a solid core, a secondary
layer (chips, droplets, embers, dust) and a residue (scorch, wet patch, crack) that fades. No full-screen flashes, no neon outlines.

## Interface
Quiet, thin, high-contrast; text at least 15 pt equivalent on iPhone. One accent colour at a time (the active element). Numbers only where
they help a decision. Original geometric element glyphs. Respects safe areas and thumbs: nothing important under the palms.

- **Elements are matter.** An element is a stone of its own stuff (cut sandstone, deep water, crusted lava, pale mist) with its sign in bone
  white on it. The chosen one is in full light with a bone-white ring and drifts slowly; the others are half dark. Shape first, light
  second, colour last.
- **Nothing in a fight has a box.** What must be read lies on one dark shade that fades out on all four sides; what belongs together
  shares one. A gauge is a channel cut into that shade, its fill lit along the upper third. A gauge that has nothing to say is not there.
- **Panels are slate, what matters is bronze.** Very low grain, never enough to touch a letter; edges are a rounded strip of bronze lit
  from the upper left. Brushed bronze is for the one main button and the chosen segment, nothing else.
- **Faces are the fighters' own**, taken from the characters in the game, on their element's dark tint. Not met yet: a silhouette.
- **One hand for all type**: Quarter Court for names, buttons and numbers, Quarter Text for sentences.
- **Movement has a place it comes from**: a page folds about the bronze rule, the pause slab out of the pause button, the controls in from
  the edge under the thumb. 0.05 to 0.25 s, never in the way of a finger, none with reduced motion.

## Mobile budget (iPhone 12 / A14 class at 60 fps)
| Per frame, quality 2 (`tools/scripts/capture.sh ... ` prints `[stats]`) | Budget |
|---|---|
| Draw calls (all passes) | 180 typical, 240 peak |
| Primitives (all passes incl. shadows) | 220k typical, 320k peak |
| Texture memory (all assets, compressed) | 160 MB |
| Transparent overdraw | at most 2 layers per effect, no full-screen transparent passes |
| Lights | 1 shadowed sun, at most 3 small shadowless omnis at once |
