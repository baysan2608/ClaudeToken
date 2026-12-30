# Mastery

**Order 2, after 'rules'.** Reasons to fight Mason a fifth time: things to show each rival, a room where every attack waits for all its answers, a defeat that says what beat you, a reward one puts on at once, and Gauntlet runs that differ.

## Files

MAY CHANGE: game/match/* (new marks.gd, answers.gd), game/ui/* pages, cards and texts (path_page, practice_page, result_card, match_hud, lesson_card, boon_card, looks, look_page, ui_text; not touch_controls, touch_layout and the hub, except to
read them), game/scenarios/* (progression.gd: only new keys, old saves stay valid; new scenarios), game/tests/ui/*, game/tests/game/*, tests of their own; docs/GAME_DESIGN.md, docs/CONTROLS.md, docs/BALANCE.md, rows M1, M2 ... in
docs/TUNING_LOG.md.
MAY NOT CHANGE: rules and numbers of the fight (game/core, game/combat, the rivals' brains), game/presentation, shaders, models, the look of the existing pages (type, colours, spacing: docs/ART_DIRECTION.md and game/ui/ui_style.gd are the law).

## Brief

PROJECT. Fourfold: a one-on-one duel with four elements for iPhone and iPad, Godot 4.7.2, typed GDScript. Read CLAUDE.md, HANDOFF.md, docs/GAME_DESIGN.md in full, docs/COMBAT_SPEC.md (the answers to every attack, the new moves: ride, sent wall, stone on stone, fire
from the kilns, loaded wind, strike on the run), docs/ART_DIRECTION.md (interface). The interface was finished yesterday by another team: what you add must look as if they had made it. No franchise words, no names of AI models.

Everything here is optional for the player: nobody is held up, nothing blocks the path, no list is pushed at a beginner. Before the first win over Mason none of it is seen.

1. MARKS: three things to show each rival, in both meetings (10 x 3 = 30). A mark asks for a way of fighting and never for grinding: "Hit Mason with his own stone, twice in one duel", "Shoot one of his stones out of the air", "Win a round without raising a wall"; "Send Tide's ice back",
   "Boil a wave to steam before it reaches you"; "Take the heat out of Ember's lava and throw the rock"; "Turn Vane's bolt"; "Use all four elements in one round against the Warden"; second meetings use the new moves (a sent wall that hits, a strike out of a ride, fire taken from a kiln
   and thrown, two strikes on the run). Find the thirty yourself, one easy, one that teaches the rival's idea, one for experts. Each is judged from the events and states of the simulation by one small, tested condition (LessonTracker's way), counts whether the duel is won or lost
   unless it says "win", at every level, and must be possible: the scripted player or a test sequence reaches every one of them.
   Shown: on the card of the rival (Practice and Path: three small stamps, their words one tap away), in the pause page of a duel, and at the entrance only the next open one, one line, after the first win. In the fight, when it is done: a short line and a sound that exists, never during
   a threat. On the result card: the new stamp. Three marks of one rival open something to wear (item 4).
2. THE ANSWERS: one room in Practice in place of the drills without a goal (keep their ids working for old saves). Pick an attack out of eight to ten (stone, heavy stone, water lash, ice lance, wave of lava, blaze, bolt, cyclone, sent wall ...), a partner throws it at an even pace, and a card shows
   as many empty places as there are answers. Whatever the player does that really answers it fills a place with its name ("Caught it", "Turned it", "Drew its heat", "Behind a wall", "Froze it", "Shot it down", "Stepped aside", "Perfect guard"). After three tries without a new one it hints at one with one
   short sentence. Health does not run out. All found: a stamp for that attack. This is the game's best idea, make it the best room: quick to restart, no text to read before one may play.
3. WHAT BEAT YOU. The card after a lost duel says it in one line, from what really happened: "Most of it: ice lances (4 hits)", or "You were open after your own throws" or "Your Balance broke three times", whichever cost most; and one button "Practise it" that opens the Answers at that attack (or the lesson that fits).
   A fair sentence, never mockery. It must be right: tests with staged rounds.
4. WORN AT ONCE. When a medal, marks or the Gauntlet open something, the result card shows the fighter wearing it with "Wear it"; a newly opened technique gets "Try it" (the trial or room where it is used). Ten marks sets are too many: make four to six new things out of what exists (colour of tunic and wraps, a sash worn
   another way, wrapped forearms or bare ones, all from the outfits in the game), each opened by a sensible number of marks.
5. GAUNTLET RUNS THAT DIFFER. The first run stays as it is. After the first cleared or third started run: order of the first four rivals, court and light from a seed; two in five are the second meeting on Standard and Expert; four to six new boons that open ways to fight instead of changing a number (they may only
   switch on what the rules can already do: a technique of another kit, a longer ride, a wall that starts to roll by itself ...); a run of the day with the same seed for everybody (date only, no server), its best score kept for that day.
   Difficulty: game/match/gauntlet_lab.gd before and after; the share of cleared runs per level stays within 10 % of today.

LIMITS. Touch first: iPhone SE to iPad 13, a third of an iPad window, large hands and small; nothing smaller than 44 points to press; keyboard and gamepad reach everything. Texts short and plain (docs/GAME_DESIGN.md, Words). No new draws in a fight except one short line. Old saves load, with marks starting empty.
TESTS: every mark reachable and never given for nothing (40 rounds of the scripted player per rival: none of the "expert" marks more than twice); the Answers find every listed answer when it is done and none that was not; the defeat line right in ten staged defeats; seeds give the same run twice; the random player
(game/dev/run_monkey.gd, 20 minutes) without trouble; tools/scripts/test_all.sh green.
PROOF. Pictures at phone size, SE, iPad and a third of an iPad: rival card with stamps, pause page, line in the fight, result card after a win with a new mark and after a loss, the room of Answers at the start, half way and finished, "Wear it", a run of the day. Say plainly what still looks wrong or feels thin.
