# Paused work

Paused on 26 December at the owner's request, and taken up again the same day: these are the copies from the pause. Two pieces of work were still being built and are **not in the game**: neither has been reviewed or
passed the full test run in its last state. Everything else on this branch is merged and tested.

| Piece | In the bundle | Still to do |
|---|---|---|
| `body`: movement (`body-brief.md`) | Two finished commits: three-strike chains with kicks, new evades, a leaning run, a build, bearing and win per rival, falls that find room beside walls. One WIP commit: docs, foot report, `fight_stills.gd` | Check it against the brief's proofs, all tests, independent review, fixes, merge |
| `return`: reasons to come back (`return-brief.md`) | One finished commit: a Gauntlet run survives the app being closed (item 1). One WIP commit: the playable opening against the Warden (item 2), first draft filmed once, and the five second meetings (item 3): kits, courts and rows are in, tuned in the lab to 66, 59, 54, 54 and 40 % | Finish and test items 2 and 3 (looks, lines, tests, films, `docs/BALANCE.md`); item 4 (Expert that counts) is not begun; then as above |

## Going on
Both branches start from `6e03cea`. Merge `body` first; small conflicts are possible in `rivals.gd`, `TUNING_LOG.md`, `HANDOFF.md` and the test counts.

```
for k in body return; do git fetch docs/paused/$k.bundle stream/$k:stream/$k; git worktree add ../wt/$k stream/$k; done
```

Then run `tools/workflows/stream_pass.js` on each (its header explains the arguments; one round), with the brief as the work and a note of what is
already there. After merging: `--import` first, then `launch_assets.gd`, `test_all.sh`, `check_export.py`, the random player, stills. Delete this
folder when both are in. After that: new films for `docs/media`, `HANDOFF.md`, and the open and "Later" items of `docs/research/director_review.md`.
