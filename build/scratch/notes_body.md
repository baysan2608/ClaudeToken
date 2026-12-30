Body stream, start hash 8710052 (docs/research/elements/body.md). Tools: tests/anim/flow.gd (numbers), pose_dump.gd takes dash_ ride_ send_ turn_ three_, /tmp/clips.sh = build_fighter --clips.
Before numbers: build/scratch/el/ship_body/flow_before.txt, before.csv.
Done: all 7 new clips (tools/blender/clips_flow.py); item 1.
Item 2 done (rides: rig.carried, rig.bank).
Item 3 done (rig.carry_speed): cuts 335 -> 244 median, 1599 -> 751 at 90 % (flow.gd; the brief's 143/580 came from another tool and counted gait changes). /tmp/before = worktree of the start.
Item 4 done (game/presentation/anim/low_step.gd): drops 17/1 7/6 4/15 6/0 9/18 -> 1/1 8/5 2/9 3/1 3/11 a minute; the rest are runs that end in a blow, hits, and the Warden's tall style.
Item 5 done (rig.load, load_swing, heave, view _rooted_t): hips -2.7 cm at 20 kg, -6.9 at 45 against 4; forward 16/19/25 cm at release.
Item 6 done (WATER_LEAD): corr 1.00, hands 0.13 s ahead (was 0.50 behind).
Item 7 done (wall_send, hearth_draw, glide bank 18 deg, cloth.updraft). Open: cost, proof, docs, test_all, report.
All items, docs, pictures done. Open: test_all green, duel film /tmp/duel -> build/scratch/el/ship_body/duel.mp4, report.
Seen rendered at the game's camera (03:20 UTC): hard push by a gust (soles stay, body folds back, no visible jump; he left the picture after 0.25 s, so the first step after the drag is not seen), wall_send, hearth_draw, glide, holding a heavy stone while side-stepping: nothing to repair. The swing of the load itself is too small to see there, because a held stone keeps him turned to his rival. duel.mp4 (20 s, Mason) is in ship_body.
Next: review list of the lead; then, on the lead's word, merge the main line, take fighter.blend/glb from it, build_fighter.py --clips, test_all --import.
Review round (30 Dec): repairs 1-7 done in code (commits 6506550..17434a4), EB8-EB14 in the tuning log. Clips untouched: still to do with them: Earth's ride trunk upright + palms down (clips_flow.py RIDE_EARTH), hearth_draw from the hips, wall_send hands straight to the stance, footwork per element (review 9, 10).
Second review A-D done, people merged, clips rebuilt (9b6b145), test_all green. validate_fighter: only ember_vest 1.97 % in deflect@c, same on the main line's own files. Not done: footwork by element (part of point 8).
