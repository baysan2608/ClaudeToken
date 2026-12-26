# Art direction — Fourfold

One page every visual, audio and UI change is judged against.

## Place
**The Quarter Court**: a stone training court cut into the shoulder of a high mesa, above a sea of evening cloud. It was built by
surveyors and water engineers, not monks: dry-laid limestone and dark basalt, stepped cisterns, oxidised-bronze fittings, wind vanes,
canvas awnings. No temples, dragons, pagoda roofs, animal totems or national/tribal costume cues; nothing that recalls an existing franchise.

## Look
- **Restrained stylised realism.** Real material response (roughness, normal, AO, wear) on simplified, confident shapes. Detail is
  concentrated at eye level and at edges; large surfaces stay calm so fighters and hazards read instantly.
- **Light:** low warm sun (about 25-35 degrees), cool sky fill, long soft shadows, thin haze that separates foreground, court and distance.
  Bright side / shadow side is visible on every fighter. Blacks are never crushed: shadowed walls keep texture.
- **Palette:** limestone `#B9A88C`, basalt `#3D3F44`, bronze `#7A6A45` with verdigris `#5F8A7C`, canvas `#D8CDB4`, indigo `#2A3450`,
  madder `#8C3B2A`. Saturated colour is reserved for the elements.
- **Element accents:** earth `#C08A4A` ochre, water `#4FA3C7` clear blue, fire `#F0742B` orange (lightning `#BFD4FF`), air `#BFD9CC` pale sage.
- **Value hierarchy in combat:** 1 hazards and telegraphs, 2 fighters, 3 interactable matter, 4 arena, 5 backdrop.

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

## Mobile budget (iPhone 12 / A14 class at 60 fps)
| Per frame, quality 2 (`tools/scripts/capture.sh ... ` prints `[stats]`) | Budget |
|---|---|
| Draw calls (all passes) | 180 typical, 240 peak |
| Primitives (all passes incl. shadows) | 220k typical, 320k peak |
| Texture memory (all assets, compressed) | 160 MB |
| Transparent overdraw | at most 2 layers per effect, no full-screen transparent passes |
| Lights | 1 shadowed sun, at most 3 small shadowless omnis at once |
