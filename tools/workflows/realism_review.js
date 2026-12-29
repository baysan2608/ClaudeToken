export const meta = {
  name: 'fourfold-realism-review',
  description: 'Five specialists judge realism, motion, physics and interface against real footage and the best phone games, then one plan',
  phases: [
    { title: 'Review', detail: 'people, place, image, motion and physics, interface: pictures first, small experiments where a claim hangs on them' },
    { title: 'Plan', detail: 'one director checks the claims, sets the look to aim for and cuts the work into streams' },
  ],
}

// args: {root, evidence, known, owner?, focus?, areas?, plan?, prefix?}
//   evidence  folder with films (contact sheets, frames), large stills and interface stills
//   owner     what the owner asked for, in their words        focus   what this review is about and what already exists (replaces the paragraph on the look)
//   areas     [{key, work}] instead of the five below         plan    what the director must also do or know
//   prefix    of the proof folders and throwaway checkouts, so that two reviews do not share them
const { root: ROOT, evidence: EV, known } = args
const PRE = args.prefix || 'rl'
const OWNER = args.owner || 'make it perfect, smooth motion, visually stunning, realistic graphics, realistic environment, and amazing physics, and very nice UI, HUD, and every single thing.'
const FOCUS = args.focus || `So far the look was "restrained stylised realism" (docs/ART_DIRECTION.md). The owner wants it to look REAL now: believable stone, skin, cloth, hair, water, fire, light and weight, while a duel stays readable on a phone and runs at 60 fps on an A14.`

const COMMON = `Project "Fourfold": an original elemental martial-arts duel game for iPhone and iPad, Godot 4.7.2 (typed GDScript, Mobile renderer -> Metal on iOS).
The owner's words, today: "${OWNER}"
${FOCUS}
You review the state in ${ROOT} (read-only for you: change nothing outside ${ROOT}/build/scratch/). Read HANDOFF.md, docs/ART_DIRECTION.md and the docs of your area in docs/ first.

Evidence that is already rendered (look at it with the Read tool, contact sheets first, then single frames at full size):
- ${EV}/<rival>/  films of the five duels with touch controls at 1280x592: sheet.jpg, frame_*.jpg (every 0.4 s), log.txt (draw calls and memory)
- ${EV}/stills/  the same duels at 1920x888 by five cameras: game, rival, rival_face, player_side, pair
- ${EV}/ui_*  the interface on an iPhone 12, an iPhone SE and an 11 inch iPad
Tools (Linux, 4 shared cores, no GPU, other people at work): tools/scripts/godot.sh (--headless for logic, --render for pictures), tools/scripts/capture.sh (films), game/tests/anim/fight_stills.gd and game/dev/duel_stills.gd (stills of chosen moments), game/tests/vfx/vfx_stage.gd (single effects),
Blender 4.5 as a Python module (/home/user/tools/bpyenv/bin/python; bpy, numpy, PIL). Engine class docs of the exact version: /home/user/tools/doc/doc/classes/*.xml. WebSearch works (never put this project's name or anything personal into a query).
ONE render at a time across everybody: write 'flock -o /tmp/fourfold_review.lock timeout 900 ...' before each --render call (it waits its turn: run it in the background with an output file if it may take over 9 minutes), and render only what the evidence does not show. Give every headless run a save of its own: FOURFOLD_USERDATA=${ROOT}/build/scratch/ud_<your area>.
EXPERIMENTS: where a proposal hangs on whether it really looks better, try it. Make a throwaway checkout (git worktree add --detach /home/user/wt/${PRE}_<your area> HEAD && cp -r ${ROOT}/game/.godot /home/user/wt/${PRE}_<your area>/game/), change it there as roughly as you like, render the same picture before and after, save both in ${ROOT}/build/scratch/${PRE}/proof_<your area>/, keep the change as a .patch file beside them and remove the checkout with git worktree remove --force. At most three experiments, small ones. A finding with a before/after picture counts for much more than an opinion.
Rules of the project: everything is original and made by scripts in this repository (no downloaded or bought assets, no scans, no other game's look), budgets of docs/ART_DIRECTION.md (a finding may ask to change one, with a reason), and no engine rebuild.
Known and not worth reporting again: ${known}

How to judge: hold the picture beside what a photograph or film of the same thing would show, and beside the most realistic action games on phones. Be strict and concrete. Say what a player notices, not what a programmer would like. Look before you claim: every finding needs a frame path, a measurement, a test or a file:line you have read yourself.
Report at most 8 findings, the most valuable first; leave out what you are not sure of or mark it. Also name the 2 or 3 things that are already at the bar, so that nobody breaks them.
Do not write any AI model name into files.`

const FINDINGS = {
  type: 'object',
  properties: {
    score: { type: 'number', description: '0-10 for your area against the most realistic premium phone games; 5 = competent indie' },
    verdict: { type: 'string', description: 'three sentences: what gives it away as not real, or not smooth, first' },
    keep: { type: 'array', items: { type: 'string' } },
    findings: {
      type: 'array',
      maxItems: 8,
      items: {
        type: 'object',
        properties: {
          title: { type: 'string' },
          impact: { type: 'integer', minimum: 1, maximum: 5, description: 'what a player gains: 5 = changes how the whole game is judged' },
          effort: { type: 'string', enum: ['S', 'M', 'L'], description: 'S under an hour, M a few hours, L a day of an engineer' },
          evidence: { type: 'string' },
          proof: { type: 'string', description: 'paths of before/after pictures and the patch, if you tried it; what you saw' },
          fix: { type: 'string', description: 'concrete, with the files, the method and its cost per frame and in memory' },
          sure: { type: 'boolean' },
        },
        required: ['title', 'impact', 'effort', 'evidence', 'fix', 'sure'],
      },
    },
  },
  required: ['score', 'verdict', 'keep', 'findings'],
}

const AREAS = args.areas || [
  { key: 'people', work: `THE FIGHTERS AS REAL PEOPLE. Skin (tone variation, sheen, light through ears and fingers, pores at the closest camera), faces (planes, eyes with wet highlights and lids, brows, lips, expression in a strike, a hit, a win), hair (strands and an uneven edge against caps of one colour), hands, proportions, muscles under strain; cloth (weave, seams, folds that follow the pose, thickness of edges, wear, wetness in rain, dust after a fall, scorch after fire); contact with the floor. At the game camera, the rival camera, the entrance and the result card. How the fighter shader is built (game/presentation/fighter_view.gd, shaders, tools/blender/fighter_*.py, game/assets/characters) and what more texture, normal detail and shading model it can carry.` },
  { key: 'place', work: `THE COURTS AS REAL PLACES. Quarter Court at dusk and in the morning, Cistern at dusk and in the storm, Kiln Yard at night. Geometry (edges too straight, tiles too even, walls too clean, repeated parts), materials (does limestone look like limestone at 2, 8 and 20 m; variation, wear where feet go, dirt in corners, moss, grass and weeds in joints, sand, leaves, chips), vegetation (trees and shrubs against real ones; movement in wind), water (depth, reflection, foam at edges), what lies beyond the wall and the sky with its clouds, scale cues, signs of use. How it is built (tools/blender_env, tools/textures, docs/ENVIRONMENT.md) and where more detail costs little (baked normal and light, decals, MultiMesh scatter).` },
  { key: 'image', work: `LIGHT AND THE CAMERA'S IMAGE. The whole picture as a photograph: exposure, contrast, tone curve, white balance and colour separation between sun and shade (measure: is the dusk one orange wash?), black level, highlights, bloom, haze with depth, contact shadows and occlusion where things touch, bounce light, reflections on wet and polished things, light from fire, lava and lightning on people and floor, shadow sharpness near and far, aliasing and shimmer in motion, depth of field in staged shots, film-like finishing without a filter look. Research with sources what the Mobile renderer of Godot 4.7 really offers on Apple GPUs (compositor effects, lightmaps, reflection probes, SMAA or FXAA or MSAA, half resolution, colour LUT) and what shipped phone games do. Prove your two or three strongest proposals with before/after pictures of the same frame.` },
  { key: 'motion', work: `SMOOTH MOTION AND PHYSICS. (a) Smoothness: is every picture between two simulation steps interpolated (fighters, bodies, effects, camera) at 60 and 120 Hz; measure jerk and pops frame by frame: root and hips speed, foot sliding, blends between clips, starts, stops and turns, camera acceleration, hit-stop in and out. Use headless traces and numbers, then look at the worst places. The movement piece (kicks, evades, builds, guards per rival) was merged today without an independent critique: give it one. (b) Physics on screen: how stone breaks, chips fly, bounce, roll and come to rest; weight of a thrown boulder; how lava, water and mud flow, splash and settle, how ice shatters; how cloth, sash and hair answer to speed, wind, blows and water; how bodies fall, slide and get up; what the world does (dust, leaves, banners, water surface, lanterns) when force passes. The simulation in game/core and game/combat decides the fight and must stay deterministic: anything new here is for the eye only. Name what would make somebody say "look at that".` },
  { key: 'interface', work: `INTERFACE AND HUD AS AN OBJECT OF BEAUTY. Title, path, practice, settings, looks, lesson cards, the HUD in a fight, result card, pause, on an SE, a notch iPhone and an iPad. Layout, type, spacing, material of panels and buttons, icons, portraits, colour, motion of every appearance and change (does anything pop, jump or stop dead?), feedback of a press, consistency, calm in a fight, distance of controls from what matters. Compare with the best premium games on phones. Say precisely what looks like a prototype or a web page, and what one or two signature ideas would make this interface remembered and fit a realistic picture. Another engineer is changing path_page, practice_page, result_card and about_page right now (rematches, medals per level): judge them, but propose changes that can come after.` },
]

phase('Review')
const reports = (await parallel(AREAS.map(a => () =>
  agent(`${COMMON}\n\nYOUR AREA: ${a.work}`, { label: `review:${a.key}`, phase: 'Review', schema: FINDINGS, effort: 'high' })
    .then(r => r && { area: a.key, ...r })))).filter(Boolean)
log(reports.map(r => `${r.area} ${r.score}`).join(', '))
if (reports.length < Math.min(3, AREAS.length)) return { incomplete: true, reports }

const PLAN = {
  type: 'object',
  properties: {
    overall: { type: 'number' },
    summary: { type: 'string', description: 'five sentences for the owner, plain words' },
    look: { type: 'string', description: 'the new "Look" section for docs/ART_DIRECTION.md: what real means here, in rules an artist can be judged by, and what stays simplified on purpose' },
    rejected: { type: 'array', items: { type: 'string' }, description: 'findings that did not hold, with the reason' },
    later: { type: 'array', items: { type: 'string' }, description: 'good but not now, or only the owner can do it' },
    streams: {
      type: 'array',
      minItems: 3,
      maxItems: 6,
      items: {
        type: 'object',
        properties: {
          key: { type: 'string', description: 'one short word' },
          order: { type: 'integer', description: '1 = first; at most two streams share an order, run side by side and own different files' },
          own: { type: 'string', description: 'the files and folders this stream may change, and which it may not' },
          work: { type: 'string', description: 'a complete brief for one artist-engineer who has not seen the reviews: numbered items, each with what the player notices, evidence, what to do, how to prove it (same picture before and after), what it may cost' },
          gain: { type: 'string', description: 'what the owner will see or feel' },
        },
        required: ['key', 'order', 'own', 'work', 'gain'],
      },
    },
  },
  required: ['overall', 'summary', 'look', 'rejected', 'later', 'streams'],
}

phase('Plan')
const plan = await agent(`${COMMON}

YOU ARE THE DIRECTOR. The specialists have reviewed the game; their reports are below. Now make one plan.
1. Check the claims that would cost most: look at the frames and the before/after pictures yourself, and throw out what does not hold (say why).
2. Decide the look to aim for and write it down as rules. Realism here must come from light, material, detail and motion, not from noise: a rival must still be found at a glance.
3. Merge what is the same thing seen twice. Rank by what somebody notices in the first ten seconds of a film of an ordinary duel per hour of work, then by the first ten minutes of play.
4. Cut the best of it into 3 to 6 streams for artist-engineers who work in separate checkouts, at most two side by side, each about half a day of work, with file lists that do not overlap between streams of the same order. Write each brief so that somebody who has not seen the reviews can start at once; name the proof pictures and patches they can start from.
${args.plan || ''}
Leave out what only the owner can do (a real device, listening, money, an Apple account): put it under "later".

REPORTS:
${JSON.stringify(reports, null, 1)}`, { label: 'director', phase: 'Plan', schema: PLAN, effort: 'high' })

return { scores: reports.map(r => ({ area: r.area, score: r.score, verdict: r.verdict, keep: r.keep })), plan, reports }
