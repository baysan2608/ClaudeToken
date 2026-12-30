# Working papers of the elements round

The owner asked on 29 December for elements that look and behave like the real thing, for surroundings one can use, and for truly fluid movement.
Six specialists looked at the filmed game beside real water, fire, stone and wind, and tried their strongest ideas in the engine.

- `findings_<area>.md`: what each of them saw, proposes and proved. Pictures they name as `proof_<area>/...` lie on the machine that made them; the
  ones that matter are in `pictures/`.
- `trials/<area>/`: their patches and scripts against commit `fe1a280`. They show a direction and are rough: written fast, with absolute paths, some without
  tests. Take the idea and the numbers, write the code anew.
- The plan and the state of every stream: `../elements_review.md`. `water.md`, `fire.md`, `rules.md`, `camera.md`, then `body.md`, `answer.md` and `mastery.md` are the
  briefs, run with `tools/workflows/stream_pass.js`. Where a brief says `build/scratch/el/proof_<area>/`, take the picture of that name in `pictures/`.

Delete a trial once the stream that uses it is merged, and this folder at the end of the round.
