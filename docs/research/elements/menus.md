# Menus

**Order 2, after 'mastery' (same files).** The pages are clear and all of one hand, but they are lists on a dark board: nothing in them shows the places, the fighter or the way one has come. This stream puts pictures, the real court and a journey into them, and closes the last gaps in reading and reach.

## Files

MAY CHANGE: game/ui/* (pages, cards, widgets, texts; touch_controls, touch_layout and the hub only where 8 asks for it), game/match/* (the lines of the rivals, what the path needs), game/scenarios/progression.gd (only new keys, old saves stay valid), a new folder game/assets/ui/places
and the script that makes it (tools/ui), game/game.gd (only: how the camera and the court stand behind a page), game/tests/ui/*, docs/ART_DIRECTION.md (interface), docs/CONTROLS.md, docs/ASSET_MANIFEST.md, rows MN1, MN2 ... in docs/TUNING_LOG.md.
MAY NOT CHANGE: rules and numbers of the fight, models, shaders of the courts and fighters, the type, the colours and the shape of boards and buttons (docs/ART_DIRECTION.md, game/ui/ui_style.gd are the law).

## Brief

PROJECT. Fourfold: a one-on-one duel with four elements for iPhone and iPad, Godot 4.7.2, typed GDScript. Read CLAUDE.md, HANDOFF.md, docs/GAME_DESIGN.md (Words, the path), docs/ART_DIRECTION.md (interface) in full. Look at every page first (game/tests/ui/render_hud_screenshot.gd, --take=title,practice,path,look,settings,result)
on a phone, an iPhone SE, an iPad 13 and a third of an iPad window, and keep those pictures as "before". No franchise words, no names of AI models, no bought or generated pictures: everything is drawn by our own scripts or taken in our own courts.

1. PLACES YOU CAN SEE. Practice names its courts QUARTER, CISTERN, KILN and "LIGHT: DUSK". Instead: three cards with a picture of the court as it really looks, the light as small round swatches on the chosen card (sun low, morning, storm, night), the picture changes with the light. The pictures are taken in the game by a script
   (one per court and light, six in all, from the most beautiful place of each; about 480x270, together under 0.4 MB), so they are taken anew whenever a court changes. The same pictures stand, dark and wide, behind the entrance of a chapter on the path and on the card of the rival whose court it is.
2. THE FIGHTER IN THE COURT. Colours shows the fighter on black, small. Instead the page opens on the court itself: the camera comes round to a low three-quarter place before him, the board shrinks to the list at the right, his clothes change at once in the real light, a drag turns him, and he shifts his weight, tightens a wrap,
   takes his stance (clips that exist). Leaving it, the camera returns without a cut. In the menu of a running duel the rival stays where they are and nothing of the fight moves on. Cost: no second rendering of him, the court behind the other pages stays as cheap as it is today.
3. THE PATH AS A WAY. A long list says "task list". Try it as a journey: five chapters as places on one drawn relief of the valley (our town, aqueduct, cistern, kilns, storm over the lake; fine gold line on slate, made by a script), the steps as marks along a line, the next one large with its card, finished ones lit, medals and stamps on them;
   one thumb moves along it, "Continue here" is always in reach, pad and keyboard walk it step by step. Draw it at phone size first. Show old and new to a critic who has not worked on it: if they do not prefer the new one clearly, keep the list and give its chapters a band with the picture of their place instead. Say which it became and why.
4. PAGES THAT MOVE. Opening, changing page, choosing, a stamp or a medal that arrives: short (120 to 220 ms), with weight, one idea for all (the board unfolds from the pressed row, the content follows by two steps of 30 ms), never in the way of the next tap, cut short by it. With "Reduce motion" only a fade. 60 pictures a second on the smallest
   phone: no new blur, no more than 6 draws added.
5. READING. Text size 100, 115 and 130 % in Settings (follows the size the device asks for if the engine tells it), all pages, cards, lines in the fight and labels on the buttons keep their shape without cut words; one line of description under the chosen item in Practice on a phone, where there is none today; contrast at least 4.5 to 1 everywhere.
6. SPACE. iPad: two columns where a page has them to fill (Path: map and card; Settings: groups side by side), no line longer than 70 letters. In a third of an iPad window the board uses the height it has. The CANCEL of a hint or a trial does not stand beside the medal clock any more: nobody may leave by mistake (hold or ask once).
7. RIVALS WHO REMEMBER. Their lines before and after a duel come from what was: first meeting, lost to you, beat you twice, won by a hair, with which element you beat them last, back after a week; and from the third chapter on they hint at the storm and at the Warden, a thread one can follow. Sixty to ninety short lines in the voice each has
   already (docs/GAME_DESIGN.md), never twice in a row, never mocking after a third defeat but a piece of true advice. The player's answers stay dry and short.
8. REACH. Everything new works by touch (44 points), keyboard and gamepad, with a visible focus; the random player (game/dev/run_monkey.gd) walks through all pages for 20 minutes without trouble.

LIMITS. Starting time and memory: pictures load with the page, not at the start (under 3 MB of texture while open). Old saves load. No page needs an explanation.
PROOF. Before and after of every page at the four sizes, a film of the page changes (2 s, 30 pictures a second), the court cards in all six lights, Colours in three courts, the path in both versions, text at 130 % on the iPhone SE. Say plainly what still looks wrong or feels thin.
