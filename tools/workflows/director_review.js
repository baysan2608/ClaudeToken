export const meta = {
  name: 'fourfold-director-review',
  description: 'Strict review of the whole Fourfold game by six specialists, then one plan of work',
  phases: [
    { title: 'Review', detail: 'six specialists look at films, stills, numbers and code' },
    { title: 'Plan', detail: 'one director checks the claims, ranks them and cuts them into streams' },
  ],
}

// args: {root, evidence, known}   evidence: folder with films (contact sheets, frames) and interface stills
const { root: ROOT, evidence: EV, known } = args

const COMMON = `Project "Fourfold": an original elemental martial-arts duel game for iPhone and iPad, Godot 4.7.2 (typed GDScript, Mobile renderer -> Metal on iOS).
The owner wants it "as good as possible until it reaches a AAA studio level and is really good and usable on iPhone and iPad".
You review the state in ${ROOT} (read-only for you: change nothing outside ${ROOT}/build/scratch/). Read HANDOFF.md first, then the docs of your area in docs/.

Evidence that is already rendered (look at it with the Read tool, contact sheets first, then single frames):
- ${EV}/<rival>/  films of the five duels with touch controls at 1280x592: sheet.jpg, frame_*.jpg (every 0.4 s), log.txt (draw calls and memory)
- ${EV}/ui_phone, ui_se, ui_ipad11  stills of the interface on an iPhone 12, an iPhone SE and an 11 inch iPad
Tools (Linux, 4 shared cores, no GPU, five other reviewers at work): tools/scripts/godot.sh (--headless for logic, --render for pictures), tools/scripts/capture.sh (films), game/dev/duel_stills.gd (stills of chosen moments),
game/tests/ui/render_hud_screenshot.gd (interface stills). ONE render at a time across all reviewers: put 'flock -o /tmp/fourfold_review.lock' before each --render or capture.sh call, wrap it in timeout, and render only what the evidence does not show.
Give every headless run a save of its own: FOURFOLD_USERDATA=${ROOT}/build/scratch/ud_<your area>.
Known and not worth reporting again: ${known}

How to judge: the bar is the best premium action games on phones and tablets. Be strict and concrete. Say what a player notices, not what a programmer would like. Look before you claim: every finding needs a frame path, a measurement, a test or a file:line you have read yourself.
Report at most 9 findings, the most valuable for players first; leave out what you are not sure of or mark it. Also name the 2 or 3 things that are already at the bar, so that nobody breaks them.
Do not write any AI model name into files.`

const FINDINGS = {
  type: 'object',
  properties: {
    score: { type: 'number', description: '0-10 for your area against the best premium mobile games; 5 = competent indie' },
    verdict: { type: 'string', description: 'three sentences: what holds the area back most' },
    keep: { type: 'array', items: { type: 'string' } },
    findings: {
      type: 'array',
      maxItems: 9,
      items: {
        type: 'object',
        properties: {
          title: { type: 'string' },
          impact: { type: 'integer', minimum: 1, maximum: 5, description: 'what a player gains: 5 = changes how the whole game is judged' },
          effort: { type: 'string', enum: ['S', 'M', 'L'], description: 'S under an hour, M a few hours, L a day of an engineer' },
          evidence: { type: 'string' },
          fix: { type: 'string', description: 'concrete, with the files' },
          sure: { type: 'boolean' },
        },
        required: ['title', 'impact', 'effort', 'evidence', 'fix', 'sure'],
      },
    },
  },
  required: ['score', 'verdict', 'keep', 'findings'],
}

const AREAS = [
  { key: 'fighters', work: `FIGHTERS, ANIMATION AND CAMERA. Do the two read at a glance at 10 to 16 m on a phone (silhouette, value against floor and wall, size in the frame)? Do poses, weight, anticipation, contact, recovery and transitions look like martial arts or like a toy? Faces, hands, cloth. Entrances, knockdowns, wins. Does the camera frame the duel well, keep calm, use the height of the picture, avoid hiding the rival behind the player or behind controls? Compare the five rivals: are they five people? Take close stills where you need them (fixed --cam).` },
  { key: 'world', work: `EFFECTS, MATERIALS, LIGHT AND THE THREE COURTS (Quarter Court at dusk and in the morning, Cistern at dusk and in the storm, Kiln Yard at night). Stone, lava, water, ice, steam, fire, wind, lightning: which still look like game-engine defaults, which are beautiful? Impact marks, light on the surroundings, scale, layering, readability of a threat against the ground. Composition, colour, depth and life of each court. Anything broken, flat, repeating, flickering or empty.` },
  { key: 'interface', work: `INTERFACE AND THE FIRST HOUR. Go through it as a newcomer: launch, title, first lesson, the lessons of the four elements, first duel, defeat, victory, medals, looks, practice, Gauntlet, settings. Is every screen understood at once, beautiful, consistent, and comfortable for thumbs on an iPhone SE, an iPhone with a notch and an iPad (also in narrow iPad windows)? Is the HUD calm? Is any text too small, too long, clumsy or wrong? Is anything taught too late or never? Accessibility. Read game/ui, game/match/training_path.gd, lesson_tracker.gd, the text tables.` },
  { key: 'feel', work: `FEEL, SOUND AND HAPTICS. From the press to the picture: input buffering, start-up frames, cancel rules, hit stop, camera kick, knock-back, sound and haptic of every action of the four elements, measured in the sim and in the code (game/match/input_lab.gd, docs/COMBAT_SPEC.md, docs/TUNING_LOG.md). Which actions feel weak, late or alike? Does a perfect guard feel like the best thing in the game? Which events have no sound, or one that is too quiet, too long, repeated without variation (analyse game/assets/audio with python: loudness, spectrum, length; docs/AUDIO.md)? Does the music follow the fight? Nobody can listen here: say what you measured.` },
  { key: 'staying', work: `DEPTH AND STAYING POWER. What does a player do in minute 1, hour 1, hour 5, week 2? Is there a reason to come back, a skill to grow, a secret to find, a story to care about? Study docs/GAME_DESIGN.md, BALANCE.md, game/match, game/scenarios. Compare with what the best premium duel and action games for phones offer (use WebSearch; never put this project's name or any personal data into a query). Propose the few additions that would give most per hour of work with the systems that exist (no online service, no purchases, no new engine features), and what to cut or polish instead.` },
  { key: 'engineer', work: `STABILITY, SPEED AND THE DEVICE. Read the code as an engineer who has shipped games on iOS: app life cycle (calls, background, audio session interruption, low power mode, memory warnings), launch time, thermal behaviour, 60 Hz sim against 60/120 Hz displays, allocations per frame, texture memory per court, overdraw of transparent effects on Apple GPUs, shader compilation hitches, saves, rotation and window changes on iPad, external display, keyboard focus. Run the benchmark and the random player (docs/PERF.md; --fixed-fps 60). Look for real bugs in the code written most recently (git log -40). Prove each with a reproduction where you can.` },
]

phase('Review')
const reports = (await parallel(AREAS.map(a => () =>
  agent(`${COMMON}\n\nYOUR AREA: ${a.work}`, { label: `review:${a.key}`, phase: 'Review', schema: FINDINGS })
    .then(r => r && { area: a.key, ...r })))).filter(Boolean)
log(reports.map(r => `${r.area} ${r.score}`).join(', '))

const PLAN = {
  type: 'object',
  properties: {
    overall: { type: 'number' },
    summary: { type: 'string', description: 'five sentences for the owner, plain words' },
    rejected: { type: 'array', items: { type: 'string' }, description: 'findings that did not hold, with the reason' },
    later: { type: 'array', items: { type: 'string' }, description: 'good but not now, or only the owner can do it' },
    streams: {
      type: 'array',
      minItems: 2,
      maxItems: 5,
      items: {
        type: 'object',
        properties: {
          key: { type: 'string', description: 'one short word' },
          order: { type: 'integer', description: '1 = first; streams of the same order run side by side and own different files' },
          own: { type: 'string', description: 'the files and folders this stream may change, and which it may not' },
          work: { type: 'string', description: 'a complete brief for one engineer who has not seen the reviews: numbered items, each with what the player notices, evidence, what to do, how to prove it' },
          gain: { type: 'string', description: 'what the owner will see or feel' },
        },
        required: ['key', 'order', 'own', 'work', 'gain'],
      },
    },
  },
  required: ['overall', 'summary', 'rejected', 'later', 'streams'],
}

phase('Plan')
const plan = await agent(`${COMMON}

YOU ARE THE DIRECTOR. Six specialists have reviewed the game; their reports are below. Now make one plan.
1. Check the claims that would cost most: look at the frame or the code yourself, and throw out what does not hold (say why).
2. Merge what is the same thing seen twice. Rank by what a player notices per hour of work, and weigh the whole: the first ten minutes and the look of an ordinary duel count most.
3. Cut the best of it into 3 to 5 streams for engineers who work in separate checkouts, at most two side by side, each about half a day of work, with file lists that do not overlap between streams of the same order. Write each brief so that somebody who has not seen the reviews can start at once.
Leave out what only the owner can do (a real device, listening, money, an Apple account): put it under "later".

REPORTS:
${JSON.stringify(reports, null, 1)}`, { label: 'director', phase: 'Plan', schema: PLAN, effort: 'high' })

return { scores: reports.map(r => ({ area: r.area, score: r.score, verdict: r.verdict, keep: r.keep })), plan, reports }
