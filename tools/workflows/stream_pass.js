export const meta = {
  name: 'fourfold-stream-pass',
  description: 'One quality workstream for the Fourfold game: build, independent critique, fix, re-check',
  phases: [
    { title: 'Build', detail: 'one engineer/artist in an isolated checkout' },
    { title: 'Critique', detail: 'independent reviewer renders the game and runs the tests' },
    { title: 'Fix', detail: 'address confirmed high/medium issues' },
  ],
}

// args: {key, root, own, work, model?, effort?, rounds?, base?, alone?, report?}
// report: what is already built, in words. With it the build is skipped and the critique starts at once.
// base: the branch the stream started from. alone: the stream has a container of its own (a helper cloud session) instead of a
// worktree beside others: no queue for pictures, and the session around this workflow pushes the branch.
const { key, root: ROOT, own, work, alone } = args
const BASE = args.base || 'claude/kind-noether-t8enqd'
const buildOpts = { effort: args.effort || 'high' }
if (args.model) buildOpts.model = args.model
const ROUNDS = args.rounds || 2

const COMMON = `Project "Fourfold": original elemental martial-arts combat game for iPhone/iPad, Godot 4.7.2 (typed GDScript, Mobile renderer -> Metal on iOS).
Goal of this pass: take it from a clean block-out to the best quality we can reach, judged like a premium commercial mobile action game.
YOUR CHECKOUT (work only here): ${ROOT} (${alone ? 'the branch that is checked out' : `git worktree, local branch stream/${key}`}); Godot project ${ROOT}/game.
Read first: docs/ART_DIRECTION.md (style, palette, budgets: the bar you are judged against), HANDOFF.md, and the doc of your area (docs/*.md).
Other engineers work at the same time ${alone ? 'on other machines' : 'in other checkouts'} on other files; their work is merged with yours later. Stay inside your ownership list so merges are clean.

Tools (Linux container, 4 ${alone ? 'cores, yours alone' : 'shared cores'}, no GPU):
- tools/scripts/godot.sh (--headless for logic; --render = Vulkan software renderer). Exact-version class docs: /home/user/tools/doc/doc/classes/*.xml. VERIFY every API there (Godot 4.7).
- tools/scripts/capture.sh renders the real game to stills + contact sheet + draw-call/primitive stats; read its header for modes, --cam (fixed or orbit camera), --nohud, --every, --size. ${alone
    ? 'A picture of 1280x592 costs about 3 s of all cores: small pictures and few frames while you search, full size for what you judge. At most two renders at a time, each with its own FOURFOLD_USERDATA=<directory>.'
    : 'Renders queue across checkouts (flock -o /tmp/fourfold_review.lock timeout 900 ...), so capture short clips and few frames.'}
- Capture words of the game itself (after --): --autoplay=<scenario:seconds> --film=a-b,c-d (draw only these seconds) --pulse=s (one picture every s seconds) --shots=<dir>,1. tools/film/make_film.py makes a film of chosen scenes.
  LOOK at the output with the Read tool (sheet.jpg first, single frames for detail). Baseline stills: docs/media/*.jpg.
- tools/scripts/test_all.sh [--import] runs every headless check in parallel (one to five minutes). It must be fully green when you finish. Use --import after adding files or class_name scripts.
- Blender 4.5.14 as a Python module: /home/user/tools/bpyenv/bin/python (bpy, numpy, scipy, pillow). Run long bakes with 'nice -n 10'.
- Always wrap long commands in 'timeout'. Scratch files go in ${ROOT}/build/scratch/ (git-ignored).
- A usage limit can stop you at any moment without warning, and whoever goes on knows nothing of what you thought. Commit after every item, and after every
  item bring ${ROOT}/build/scratch/notes_${key}.md up to date: done, open, next step, what did not work, where the pictures are (20 lines are enough).
  If that file, commits beyond origin/${BASE} or uncommitted changes exist when you start, somebody was stopped: read the notes, git log and git diff, and go on
  from there. Do not start over and do not draw again what is already drawn.
Rules: original designs only, no franchise references or lookalikes, no downloaded or third-party assets, everything regenerable by a script in the repo. The 60 Hz simulation in game/core and game/combat is the authority; presentation never changes it.
No purchases, sign-ups or publishing. Do not push. Commit your work on the local branch in meaningful steps (git add -A && git commit), ending commit messages with:
Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01CXLsyTTc8H1SdftUzKfPVv
Do not write any AI model name anywhere else in the repo.
Report honestly: say what you verified by looking or testing, and what you did not.`

const REVIEW = {
  type: 'object',
  properties: {
    score: { type: 'number', description: '0-10 against a premium commercial mobile game; 5 = competent indie prototype' },
    better_than_before: { type: 'boolean' },
    issues: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          severity: { type: 'string', enum: ['high', 'medium', 'low'] },
          title: { type: 'string' },
          evidence: { type: 'string', description: 'frame path, test output or file:line' },
          fix: { type: 'string' },
        },
        required: ['severity', 'title', 'evidence', 'fix'],
      },
    },
    tests: { type: 'string' },
    stats: { type: 'string', description: 'measured draw calls / primitives / texture memory if relevant' },
  },
  required: ['score', 'better_than_before', 'issues', 'tests'],
}

let report = args.report || await agent(`${COMMON}

YOUR STREAM: ${key}. You own ONLY: ${own}.

${work}

Work iteratively: build, render, look, compare with the baseline and the art direction, improve. Do not stop at the first version that works; stop when you would be proud to ship it.
Finish with a report (under 350 words): what changed, new files, how to regenerate, screenshot paths, test_all.sh result, measured stats, API or node names other code must use, known limitations.`,
{ label: `build:${key}`, phase: 'Build', ...buildOpts })

if (!report) return { key, report: null, reviews: [], stopped: 'the builder was stopped before its report: run again with the same args, it goes on from its notes' }
const reviews = []
for (let round = 1; round <= ROUNDS; round++) {
  const r = await agent(`${COMMON}

You are an independent, demanding art/tech director reviewing the "${key}" stream. READ-ONLY: do not edit or commit repo files (scratch: ${ROOT}/build/scratch/review_${key}_${round}/).
The engineer was asked:
${work}

Their latest report (treat claims as unproven):
${report}
${round > 1 ? `\nEarlier review issues that should now be fixed (check each one):\n${JSON.stringify(reviews[reviews.length - 1].issues)}` : ''}

Check: git diff against ${alone ? 'origin/' : 'branch '}${BASE} (ownership respected? code quality? leaks? per-frame allocations?), run tools/scripts/test_all.sh, render the relevant scenes yourself including close-ups and the normal gameplay camera, LOOK at the frames, and compare with docs/media and docs/ART_DIRECTION.md.
Report concrete problems only, each with evidence and a specific fix: visual artefacts, things that still look like a prototype, broken or regressed behaviour, readability in combat, budget overruns, unreproducible assets. "high" = players would notice at once or something is broken; "medium" = clearly below the bar; "low" = polish.`,
  { label: `review${round}:${key}`, phase: 'Critique', effort: 'medium', schema: REVIEW })
  if (!r) break
  reviews.push(r)
  const todo = r.issues.filter(i => i.severity !== 'low')
  log(`${key} round ${round}: score ${r.score}, ${todo.length} high/medium issues`)
  if (!todo.length) break
  const fixReport = await agent(`${COMMON}

YOUR STREAM: ${key}. You own ONLY: ${own}.
Original task:
${work}

State so far (previous engineer's report):
${report}

An independent director reviewed the current state (score ${r.score}/10). Fix every high and medium issue, and cheap low ones. If an issue is wrong, say why with evidence instead of changing the code. Verify each fix by rendering or testing, then commit.
Issues:
${JSON.stringify(r.issues, null, 1)}

Finish with an updated full report (under 350 words) in the same format as the previous one, plus one line per issue: fixed / not fixed and why.`,
  { label: `fix${round}:${key}`, phase: 'Fix', ...buildOpts })
  if (fixReport) report = fixReport
}
return { key, report, reviews }
