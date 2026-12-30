# Fourfold controls

Fourfold is played in landscape on iPhone and iPad. Controllers and a
keyboard/mouse work too (mainly for testing). This page has two parts: a
player guide, then a technical section for anyone touching the input layer
(`game/ui/`).

---

## Player guide

### Starting

The game opens on its title screen, with a demonstration duel running behind it
(reduced motion: the still court). The first row says **Play** the first time and
**Continue** afterwards, and names what it starts: the next open item of the
Training Path, or Free Spar once everything is done. Below it: **Training Path**,
**Practice**, **Settings**, then **Controls** and **Colours** side by side. On a
new save **Comfort** stands where Colours will: it leads to Settings > Assist
(speed, hold or tap, reduced motion).

If you press Play before the court has been read from the phone, the button says
**Loading**, fills up, and the court opens by itself.

The first item is a lesson, "Footwork", and each item leads to the next: two more
lessons, a trial, then the first duel. A lesson explains one step at a time under
your gauges and lights the control it is about. Nothing is thrown at you while
you read; after 3 s, or once you do it, the card folds to one line. It opens
again for the next step, when you keep missing, and at a tap on the line. When the lesson is done the
next item starts by itself after 3 s, or at a tap on the plate. A trial is offered once, in its place before the duel. Its pause page has **Skip**, and once it has
been on the screen Continue and Next go on to the duel.

On a new save the screen shows only what has been taught: the stick, the camera
and EVADE in "Footwork", GUARD in "Hold the Line", ATTACK, then the TECHNIQUE
dial and the element chips in "Stone", Target in the first duel. A control that
arrives glows once. What you have seen stays, and Practice, duels and saves from
before always show everything. Keyboard and pad work from the start.

If you start in Practice instead, a coach walks through move, look, attack, guard, evade,
technique and switching element, one short hint at a time. It watches what you
do: each hint is ticked off when you have done it, anything you already know is
skipped, and nothing is blocked meanwhile. Your rival holds back until the guard
hint, then throws one light stone at a time, and stops while you are at half
health. **Skip** puts it away for good;
Settings > First-run hints brings it back. In lessons, trials and duels it keeps
quiet, and finishing "Footwork" puts it away as well.

### Duels and trials

- **Entrance**: the rival's name, element and character beside them. A touch
  anywhere, ATTACK or Enter skips it.
- **Trial terms**: what counts, how it is done and the time for gold and silver.
  The clock waits for "Go", after 3 s, or at a touch, ATTACK or Enter.
- **Fight**: under the rival's plate stand the rounds each of you has taken and
  the round clock, which turns amber for the last ten seconds. In a trial it is
  the clock with the medal it is still good for and how much of that is left.
- **Result**: medal, time with your best, damage taken, perfect guards and what
  each did to your points, where they lie between bronze, silver and gold, and
  what the next medal takes. After a
  defeat it says what to look for in that rival. **Next** (or **Try again**) is
  the large button; **Rematch** and **Menu** stand beside it. The buttons wake
  after 1.1 s, so a blow still being mashed cannot press one. Arrow keys or D-pad
  and Enter / A work too. After two losses in a row (not on Relaxed) **Try on
  Relaxed** stands beside them. A medal that opens colours says so on the card.

### Assist (Settings)

| Option | What it does |
|---|---|
| **Fight speed** 100 / 85 / 75 % | The whole fight runs slower: same rules, same timing windows counted in the fight's own time, so there is more real time for each. Menus and the title stay at full speed. A fight with any slowed stretch saves silver at most and sets no best time or score (a Gauntlet run counts as one fight). |
| **Guard** Hold / Tap | Tap: one press raises the guard, the next lowers it. The press still opens the deflection window. Attacking, evading or the technique lower it. |
| **Technique** Hold / Tap | Tap: one tap starts it; touch and drag again to aim, lift to release (keys and pad: press again to release). Evading, guarding or Cancel end it. |
| **Reduced motion**, **Slow motion on a perfect guard** | As named. |

The simulation sees held and released buttons either way. Lessons, objectives
and trial terms are worded for the choice (`UiText.TAP_HINTS`, `TAP_STEPS`,
`TAP_OBJECTIVES`: a new line that says "hold" about Guard or the technique needs
a tap version there).

### Colours

**Colours** (title and pause menu) opens on the court: the camera comes round to stand low
before your fighter, the board gives way to the list of sets, and what you choose is worn at
once in the light of that court. Drag beside the list, or press left and right, to turn him.
The fight is held meanwhile and goes on exactly where it was. While the first court is still
being loaded he turns on a stage of his own instead. A set opens with silver or better against one rival,
gold turns its wraps gilt, and clearing the Gauntlet opens Laurel. A locked set
can be looked at, not worn.

| Set | Opens with |
|---|---|
| Indigo | from the start |
| Rain / Plum / Forest / Saffron / Chalk | silver against Mason / Tide / Ember / Vane / Warden |
| Laurel | a cleared Gauntlet |

The sets change tunic and wraps; collar, trim and sash carry the element in hand.

Right under the two Free play cards (Practice; on a phone they are in the head of the page) are the three courts as they look (Quarter, Cistern, Kiln); the round
skies on the chosen one are its lights (low sun, morning, storm, night), and the picture changes with them. Duels,
trials and lessons keep their own; behind a rival's face is the court they are at home in.

### Touch (iPhone / iPad)

```
 +--------------------------------------------------------------+
 | (element) health              RIVAL             [target] [ || ]|   pause (top corner)
 |           Focus            health, balance                    |
 |           Balance                        (e) (e)              |   e = element chips over the
 |  objective                            (e)        [ EVADE ]    |       technique dial
 |   floating                             [ TECH ] (e)           |
 |   stick  o                                    [ ATTACK ]      |
 |   (left half)                          [ GUARD ]              |
 +--------------------------------------------------------------+
        left thumb                        right thumb
```

On an iPad the clusters sit higher, where the hands hold a tablet.

| Control | What it does |
|---|---|
| **Left half** | Floating movement stick. Put your thumb down anywhere in the left half; the stick appears under it and moves relative to where you landed. Drag further than the ring and the ring follows your thumb. |
| **Right side, empty space** | Camera. Drag to turn and tilt. |
| **ATTACK** | Tap for a fast strike. Hold (about a fifth of a second; a quarter for Earth) for a charged attack; a ring fills around the button as the strike winds up, and releasing once it is full delivers the charge. A press made while the previous move is still recovering is kept for up to 0.15 s; the ring stays empty until the strike actually starts. |
| **GUARD** | Hold to block. The moment you press is the timed deflection window: press just before a hit lands to deflect instead of merely blocking. |
| **EVADE** | Tap: a step where you are steering. Keep it down while you steer: the step goes on as a ride on your element until you let go (it costs Focus all the way, turns slowly, and a wall ends it). |
| **TECHNIQUE** | Press to acquire / shape the technique for the selected element. While you keep holding, drag the *same finger* to aim (a ring shows the range, an arrow the direction). Lift to commit. The word on the dial says what it will do right now, and no two elements share one: LIFT, CATCH, THROW (Earth), DRAW, SEIZE, STREAM, HURL (Water), HEAT, DRAIN, VENT, LIGHT, POUR (Fire), RISE, GLIDE (Air); it is dim when nothing is in reach. DRAIN also stands for a burning kiln or bowl within 9 m, LIGHT for a cold one: face it, or drag towards it. While you hold it, or when Focus runs short, a gold gauge around it shows your Focus. |
| **CANCEL** | A round red zone appears beyond the aim ring while you hold TECHNIQUE. Drag into it, or tap it with a second finger, to abort. Lifting the finger anywhere else commits. |
| **Element chips** | Four small chips in an arc over the technique dial: Earth, Water, Fire, Air, each with its own glyph and colour; the filled one is active. Tap to switch. A chip that would cover your locked rival or the marked stone turns faint until they part. Locked elements are dimmed, show a padlock and do nothing. They are disabled while a technique is held. |
| **Target** (crosshair) | Cycle the lock-on target. |
| **Pause** (top corner) | Opens the pause / settings screen. It fires when you lift your finger on the button, so a stray brush while panning the camera will not pause. |

Things worth knowing:

- A finger belongs to whatever it touched first. A camera swipe that drifts
  over ATTACK will not attack; an aiming finger that wanders across the screen
  will not turn the camera.
- You can do everything at once: move with the left thumb, guard with a right
  finger and swipe the camera with another, or move with the left thumb while
  aiming a technique with the right.
- If the app loses focus, the phone gets a call, or you pull down Control
  Centre, everything is released safely: the stick returns to zero, held
  buttons let go and a half-aimed technique is **cancelled, never fired**.

### On screen

- **Your corner** (stick side): the active element in its medallion, whose rim
  fills with what you carry (heat drawn from lava, or water), then health, Focus
  (quarter marks) and Balance, on a soft dark plate so they read over any sky.
  Health at 30 or below turns the heart red and darkens the screen edges with a
  dark red vignette, clear over the middle and light along the bottom (Flashes
  scales its pulse); below 15 Focus the gauge and the dial warn you. The
  words name the more urgent of the two: health first.
- **Below it**, the one place for words: the objective card when a scenario
  starts, then coach hints and notices. A hint shrinks to one line while an
  attack is on its way. The card stands for 2.5 s at most and
  folds the moment you strike, guard or use a technique, or an attack is on its
  way. One line stays, with the challenge's progress; once the challenge is
  mastered that line goes too.
- **Top centre**: your rival's element, name, health and balance.
- **Brackets** in white frame your locked rival, and nothing else: they go by
  the body as it is drawn, in the air and on the ground. What your technique or a
  strike would use of the place (a stone, ice, a wall, a fire) has a small ring in
  the element's colour; a stone that is too heavy says so once you ask for it.
  They lie under everything else.
- When a move is refused, the line below your corner says why in plain words:
  no stone in reach, too heavy, the reserve is full, or "Earn this in Cold Hands"
  for a technique that a trial still has to unlock.
- Single words over the fighter mark what changes your next move: PERFECT,
  DEFLECTED, EVADED, GUARD BROKEN, KNOCKDOWN, SENT BACK, RETURNED.
- An arrow around the fighter points at an attack coming from off screen; it
  grows as the attack gets closer.

### Menu

Pause opens the menu: **Resume**, **Training Path**, **Practice**, **Settings**,
**Controls**, **Colours**, **Title screen**. Esc or B steps back. The first page fits what you
are doing: in a duel the score, what to look for in the rival, **Restart round**
(the score stands) and **Restart match**; in a lesson its steps; in a trial the
goal, the medal limits and your best; elsewhere the objective. Below that, the
four moves of an element. The last row reads Leave duel / lesson / trial then;
it asks once ("Press to leave", for 3 s), so nobody walks out by mistake.
When something may hit you at once, the court stands still for 0.8 s after
**Resume**, under "Ready" and a line that runs out; what you press meanwhile is kept, so a guard
is up when the fight goes on.

- **Training Path**: a way through the valley, chapter by chapter, with the
  steps as marks on it. Slide it with a thumb; a tap on a mark brings its card, a
  tap on the card (or on the mark again) begins. The page opens on the step to go
  on with, and **Continue** stands beside the card whenever another one is
  chosen. Left and right walk step by step on keys and a pad, down is the card.
  On a tablet and in a tall window the steps of the chapter (and of the next ones)
  stand under the map as rows as well.
  A closed step says whom you have to beat. The three stamps beside a duel's card
  unfold their words.
- **Practice**: Free Spar, the lab court, the free play court and light, the five rivals and their level, trials, the ten attacks of the Answers, and
  the lab (every technique open; progress does not count while it is on). On a phone
  one line under the faces and under the trials tells of the one you touch or have in focus.
- **Controls**: your touch layout as you have set it up, keyboard, gamepad and
  one line per move for each element, with the three gauges explained below.
- **Settings**: level of the rivals (Relaxed / Standard / Expert), music and
  effects volume, control size (0.8x to 1.4x), control opacity, layout (Default /
  Compact / Wide), left-handed layout (mirrors everything, your corner of the
  HUD and the camera's shoulder included), names on every button, camera sensitivity, invert camera,
  text size (100, 115 or 130 %, at once; the engine does not tell the size the phone is set to),
  screen shake, weight of impact (how long a heavy hit holds the picture),
  flashes, haptics (also the controller's motors), the Assist group above,
  first-run hints, reset settings, reset progress (asks first), About (version, credits, licences
  of the engine and the parts it contains). Debug builds and the test lab's have two
  rows more: debug overlay and Dev tools. The store's build has neither.

The screen stays on during duels, lessons, trials and the ending. Over the title, the
menu and a result it may go dark as the phone is set.

### Controller

Prompts follow the pad that was touched last: Xbox letters, PlayStation shapes,
Nintendo letters in Nintendo's places, and for an unknown pad a small diagram of
which of the four buttons is meant. They appear in lesson cards, coach hints and
Controls > Gamepad. With Haptics on, the pulses a phone would give also drive
the pad's motors. Unplugging the pad you are playing with pauses the fight.

| Input | Action |
|---|---|
| Left stick | Move |
| Right stick | Camera (aims the technique while RT is held) |
| X / Square | Attack (tap = fast, hold = charged) |
| RB / R1 | Guard |
| B / Circle | Evade |
| RT / R2 (hold) | Technique, release to commit |
| LB / L1 | Cancel technique |
| D-pad: left / down / right / up | Earth / Water / Fire / Air |
| Y / Triangle | Cycle target |
| Start | Pause (cancels a held technique first) |

### Keyboard and mouse

| Input | Action |
|---|---|
| W A S D | Move |
| Arrow keys | Camera (aim while L is held) |
| J or left mouse button | Attack |
| K | Guard |
| Space | Evade |
| L or right mouse button (hold) | Technique; mouse movement or arrow keys aim while held |
| Esc / Backspace | Cancel a held technique, otherwise pause |
| 1 2 3 4 | Earth / Water / Fire / Air |
| Tab | Cycle target |
| Middle mouse drag | Camera |
| F1 | Toggle captured mouse-look |
| H | Show or hide the key strip along the bottom edge |

Right mouse is the technique button, so mouse-drag camera lives on the middle
button (or F1 mouse-look).

---

## Technical

### Architecture

```
PlayerInputHub (Node)                    game calls poll_frame() once per 60 Hz tick
 |- CanvasLayer 60
 |   '- TargetMarker (Control)            lock-on brackets, below the HUD (layer 70)
 |- CanvasLayer 80
 |   '- TouchControls (Control, _input)  touch state machine + drawing
 |       uses TouchLayout (pure geometry), UiScale (mm / safe area), UiArt / UiStyle (look)
 |- DesktopInput (Node)                  keyboard / mouse / gamepad, "ff_*" InputMap actions
 '- CanvasLayer 120 (process ALWAYS)
     '- SettingsPanel (Control)           the menu; pauses the tree (not when opened over the title)
         '- WayPage, PracticePage, OverviewPage, AboutPage, ControlsPage

Game also owns                           (only on a normal launch: TitleScreen.wanted())
 |- CanvasLayer 90  '- Coach              first-run hints; fed one InputFrame per tick by Game
 '- CanvasLayer 110 '- TitleScreen        title; films the demonstration, holds play input
HandedCamera (CameraRig)                 the follow camera, mirrored for left-handed touch controls; keeps a locked rival
                                         on the free side of the buttons (`room`)
GameActivity owns CanvasLayer 105         the short cover between two activities (60: between rounds)
Hud (Control)                            read-only; mirrors and keeps clear of `hud.touch`
 |- LessonCard (RefCounted)              the running lesson in the word column; drawn by Hud
 '- MatchHud (Control)                   name plate, calls, a trial's terms, lesson-done beat
     '- ResultCard                       result of a duel or trial, with buttons

GameSettings (RefCounted, user://settings.cfg)   shared via GameSettings.current()
Haptics (static)                                 Haptics.play(kind)
```

`poll_frame()` fills the touch frame and the desktop frame, copies the first
into one reused `InputFrame`, and merges the second (`InputFrame.merge_from`:
move/camera add, buttons OR, the stronger technique aim wins). Edge flags are
latched from the moment the event arrives until a poll consumes them, then
cleared. Hold the returned object only until the next poll (copy with
`copy_from` to keep it).

Game-side calls:

```gdscript
var hub := PlayerInputHub.new()
add_child(hub)
hub.paused_requested.connect(on_pause)       # panel also opens itself unless auto_open_settings_panel = false
hub.settings_panel.reset_requested.connect(...)
hub.settings_panel.practice_requested.connect(func(): hub.settings_panel.set_practice_items([...]))
hub.settings_panel.practice_selected.connect(func(id): ...)
hub.settings_panel.reset_progress_requested.connect(...)
hub.settings_panel.quit_to_lab_requested.connect(...)    # the "Title screen" row
hub.settings_panel.dev_requested.connect(...)            # Settings > Dev tools (settings_panel.dev_rows); the menu stays open
hub.settings_panel.ui_sound.connect(audio.ui)            # "ui_tap", "ui_select", "ui_back"
hub.settings_panel.progress = progression                # completion marks and the Training Path
hub.settings_panel.set_overview({title, objective, challenge, element, match, lesson, trial, device})   # before it opens
hub.settings_panel.restart_round_requested / difficulty_changed(level) / lab_mode_changed(on)
hub.settings_panel.open_page(SettingsPanel.Page.PRACTICE)                    # from the title: no tree pause

func _physics_process(_dt):
    hub.set_context({ "element": 2, "unlocked_elements": [0, 1, 2], "tech_label": "HEAT",
                      "tech_available": true, "holding": false,
                      "attack_charge": 0.05, "attack_element": 2,
                      "focus": 0.8, "stunned": false,
                      "target_screen_pos": Vector2(640, 300), "target_half": 30.0, "target_aspect": 0.56, "target_label": "",
                      "rival_screen_pos": Vector2(640, 300), "rival_half": 30.0, "rival_framed": false,
                      "hidden_controls": 0 })
    var f := hub.poll_frame()
```

`set_context` keys are all optional; an absent key leaves that hint unchanged,
`"target_screen_pos": null` hides the marker. `TargetMarker.frame(cam, foot,
height, label, aspect)` builds the four target keys (`"target_half"` is half the
target's height on screen, `"target_aspect"` its width / height). The brackets
grow to 4.4 mm half height on phones, 14.5 mm on tablets. `"rival_screen_pos"` /
`"rival_half"` are the locked opponent whatever the marker frames: element chips
fade over either; `"rival_framed": true` keeps faint brackets on them while the marker is on
something else. `"hidden_controls"` is a mask of controls that are not taught yet
(`TaughtControls.hidden(progress, id, step)`): not drawn, and a touch there belongs to the
stick or the camera. A control that leaves the mask glows once. Set `hub.target_marker.hud` so that the label keeps
off the HUD and the controls, or hides when there is no room. `"attack_charge"` is the seconds
since the player's attack action started while its tap/hold decision or charge
runs (0 while the press waits in the sim's buffer, -1 when no attack is running
or pending) and `"attack_element"` that attack's element (-1 = the selected
one); `Game.attack_ring_context(actor)` builds both.
`"focus"` (0..1) fills the gauge around the technique dial and `"stunned"` dims
the dials that cannot act; neither affects input. `hub.controls_visible = false`
hides the touch HUD (cutscenes). The touch HUD is shown automatically when a
touchscreen / mobile platform is detected or a real touch arrives;
`force_touch_ui` shows it on desktop and `emulate_touch_with_mouse` lets the
mouse act as a finger for layout testing. `hub.last_device` is "touch", "keys" or
"pad" (hint texts follow it).

HUD calls: `hud.show_activity(match_info, trial_info, lesson_info, dt)` once per
rendered frame (dictionaries: `docs/GAME_DESIGN.md`); `hud.match_hud` emits
`skip_pressed`, `next_pressed`, `again_pressed`, `menu_pressed`;
`hud.bars_visible()` is false during entrances, trial terms, knockouts, results
and the beat after a lesson.
In lessons and duels the banner, reminder and toasts stay silent, a trial keeps
the reminder: one speaker at a time. Others: `hud.scenario = def` (a new id shows the objective banner),
`hud.objective`, `hud.challenge_text`, `hud.toast(text)`, `hud.flash("perfect" |
"evade" | "lightning")`, `hud.feedback(word, colour)`, `hud.observe(events)` once
per tick with the sim's events. `hud.cards()` lists the rects in use,
`hud.is_clear(rect)` tells whether a place is free of cards and controls and
`hud.fighter_rect()` is the player's fighter on screen. The layout is worked out
once per frame; a new field that changes what is on show must clear `_lay_ok`.
`UiText.TRIAL` holds the words of the trials (numbers come from the challenge),
`UiText.OBJECTIVE` the other objective sentences; a scenario without an entry
shows its own `objective` string.

### Title and coach rules

- `TitleScreen.wanted()` is false when any argument starts with one of
  `TitleScreen.SCRIPTED` (`--autoplay`, `--scenario`, `--player=`, `--shots=`,
  `--duel=`), and in headless runs. Then neither title nor coach exists and
  "Title screen" in the menu returns to the flagship drill as before.
- While the title is up the hub is disabled. With reduced motion `Game._paused`
  holds the simulation; otherwise `GameActivity.start_attract` runs the
  demonstration, silent on the haptics and quieter than play. Leaving it covers
  the picture for 0.3 s, builds the chosen court behind the cover and uncovers
  it, so a slow load is never seen as a frozen picture. `Game.leave_title(id)`.
- `Game.next_up()` is what Continue starts. The coach runs only outside
  lessons, trials and duels.
- The coach's only touch area is its Skip button; all other touches pass by it.
  Steps: move 0.7 s, turn 26 degrees, one attack press, 0.3 s of guard, one evade, a
  technique held 0.2 s and released (cancelling does not count), one element
  switch. Finishing or skipping stores `coach_hints = false`.
- While it runs, `Coach.tame()` edits the rival's intent before the simulation
  sees it (no attack or technique before the Guard hint, 2 s to read that hint,
  then at least 6 s between attacks, never a charged one, none at 50 health or
  below) and `Coach.holds_fire()` stops the launcher's clock in the same way. The
  rival still moves, guards and evades. The simulation and the AI are untouched.

### Look

Colours, type scale, glyph ids and the menu theme live in `UiStyle`; `UiBox` is
the panel material (dark translucent slate, two cut corners, a fillet of bronze;
brushed bronze for the main button and the chosen segment);
`UiArt` draws every dial, gauge and glyph from one atlas so the whole overlay
batches. Interface copy is in `UiText`. Art and typeface are generated (`BPY_PYTHON` is
any Python with numpy and pillow, for example the one that holds the Blender
module):

```
python3 tools/ui/build_ui_font.py                        # standard library only; game/assets/fonts/quarter_{regular,bold,text,text_bold}.ttf
"$BPY_PYTHON" tools/ui/build_ui_matter.py                # needs bpy; tools/ui/matter/*.png, then the atlas
"$BPY_PYTHON" tools/ui/build_ui_panel.py                 # game/ui/art/ui_panel.png
"$BPY_PYTHON" tools/ui/build_ui_art.py                   # game/ui/art/ui_atlas.png
```

Movement and answer of every button live in one place, `MenuWidgets`: `feel()`
(one sound, one light haptic, the button gives 0.4 mm), `slide()` (the bronze plate
between segments), `Switch`, `notch()` (sliders). `MenuWidgets.moves()` is false with
reduced motion and in tests. The page's leaf and the pause slab are in
`SettingsPanel` (`_turn_to`, `_fold`): the new page takes presses at once, only its
picture turns; Resume lets the fight go on when the slab is gone (0.12 s), or at the
next press. Controls and gauges come in together from the edge of the screen,
`GameActivity.HANDS_S` before the fight (`Hud.gauges_up`); the controls answer from
their first frame. The balance bars are there only while they are not full.

The court behind Colours is one node, `CourtStage` (`game/ui/court_stage.gd`): `ready_now()`,
`enter(room)` with the share of the screen beside the board, `wear(set)`, `turn(rad)`, `leave()`.
It draws a stand-in for the player's state with his own `FighterView`, moves the camera under
`CameraRig` and gives everything back; the simulation is not touched. Over the title it switches off the game
node, not the tree, and lifts a cover that is just closing. Whoever rebuilds the staged
cameras needs to change only `_find_place()` and `_show()`.

Text sizes are "interface millimetres": physical mm on a phone, up to 1.25x on
a tablet (`UiScale.ui_unit`). The smallest role is 2.5 mm = 15 pt on an iPhone.
The player's text size is `UiStyle.text_scale`: sentences use `UiStyle.type_px` and grow
with all of it, headlines with half; names, buttons and numbers use `UiStyle.name_px`,
which stops where the width of the screen does (`UiStyle.names_max`). Cards in the fight take the largest
size at which they still fit (`UiStyle.with_text`). `run_ui_tests.gd -- --text=1.3` runs every test at that size.

### InputFrame semantics

- A tap shorter than one tick still reports `*_pressed` **and** `*_released`
  in the same frame, with `*_held == false`. Consumers must handle both edges
  in one tick.
- `tech_released` is the commit. `tech_cancel` is the abort. They are mutually
  exclusive for one hold; after a cancel the later finger lift sends nothing.
  A press and a cancel in the same tick (focus loss right after touch-down)
  arrive as `tech_pressed` + `tech_cancel`, `tech_held == false`.
- On the tick that carries `tech_released`, `tech_aim` / `tech_aim_active`
  still hold the final aim (they are cleared on the next tick).
- `cam_delta` is the sum of drag since the last poll, in radians (x yaw right+,
  y pitch up+); finger right = look right, finger up = look up (inverted by
  `invert_y`).
- `move` is y-up/forward, length <= 1, dead zone already removed and rescaled.
- `pause_pressed` is set as well as the `paused_requested` signal; use either.
- `element_select` is the Sim.Element index (Earth 0, Water 1, Fire 2, Air 3)
  and is only ever an unlocked element.

### Touch ownership rules

Decided at touch-down by `TouchControls._touch_down`, kept until up / cancel:

1. A second tap inside the visible CANCEL zone while a technique is held
   cancels it; that finger then owns nothing.
2. A touch inside a control's hit radius (visible radius x 1.12, never below
   5 mm; the nearest by distance / hit radius wins) owns that control.
   A control already held by another finger, or a disabled / locked element
   chip, makes the new finger inert (it owns nothing and is not turned into a
   camera or stick finger).
3. Otherwise the touch owns the stick if it is on the stick half
   (x < 50 % of the viewport, mirrored when left-handed) and the stick is
   free, else the camera if it is free, else it is inert.

Fingers are tracked by `InputEventScreenTouch.index` / `ScreenDrag.index`
(up to 16, plain arrays, no per-event allocation). A finger index that is
reused without an up event is treated as a cancel of the stale finger.
Events are consumed in `_input` and marked handled; the overlay uses
`MOUSE_FILTER_IGNORE`. Mouse events synthesised from touch
(`DEVICE_ID_EMULATION`) are ignored by `DesktopInput`.

### Thresholds and sizes

| Item | Value |
|---|---|
| Stick radius | `clamp(0.11 x viewport height, 9 mm, 15 mm) x control_scale` |
| Stick dead zone | 8 % of radius, output rescaled so it leaves 0 smoothly and reaches 1 at the ring; base follows the thumb past the ring |
| Camera | `0.055 rad / mm x camera_sensitivity` of finger travel (physical, so iPhone and iPad feel alike) |
| Attack charge cue | ring fills over the attack's tap/hold decision time, `max(startup, Moves.HOLD_THRESHOLD 0.18 s)` rounded up to whole 60 Hz ticks (`TouchControls.attack_charge_sec`: Earth 0.25 s, Water / Fire / Air 0.183 s), of the running attack's element (else the selected one). With the game's `attack_charge` context it follows the sim's attack action, so a press buffered behind a recovery shows an empty ring until the attack starts and a full ring means the sim has already committed the charge; without it the ring times itself from touch-down. Reads full from 1 ms before the threshold (float sums of 60 Hz steps). `charge_hold_sec` > 0 overrides the time |
| Technique aim radius | `min(0.15 x viewport height, 16 mm)` maps to aim length 1 (the cap keeps iPad drags short) |
| `tech_aim_active` | drag > `max(12 px, 2 mm)` from the press point, sticky until release |
| Cancel zone | 12 mm disc, centred >= 22 mm and >= aim radius + zone radius + 0.8 x button radius + 1.5 mm from the technique button (so aiming at full range cannot touch it); on the smallest phones up to half of it crosses the midline; entering it cancels immediately |
| Pause | fires on lift if the finger is still within 1.8 x its hit radius and the touch was not cancelled |
| Button sizes | attack 17 mm, technique 14, guard 13.5, evade 12.5, pause 9.5, target 9, element chips 8 (x `control_scale`; compact preset 0.92x size / 0.86x spread, wide 1.16x spread) |
| Element chips | on a 12.6 mm arc over the technique button, from 138 degrees (Earth, inward side) in steps of 40 to 18 (Air, beside evade). No control comes closer to the middle of the screen than 14 mm on an iPhone 12 or 6 mm on an iPhone SE. A chip fades to 35 % while the locked rival or the marked stone is under it |
| Tablet grip | screens taller than 90 mm raise both clusters by 0.2 x the excess, at most 16 mm |
| Haptics | one short pulse (12-70 ms), at least 60 ms between pulses |

Sizes are authored in millimetres from the bottom-right usable corner and
converted with `UiScale.px_per_mm` (screen DPI from
`DisplayServer.screen_get_dpi`, divided by the canvas_items stretch factor).
That keeps buttons ~12-14 mm and the cluster in the thumb corner on iPhone
(about 460 dpi) and iPad (about 264 dpi) alike. On desktop (non-mobile, no
override) the density is floored so a 96 dpi monitor does not shrink the HUD
to a sliver. If the cluster would cross the screen midline or the top edge
(small phone, large scale, wide preset) it shrinks uniformly instead of
overlapping.

### Cancellation

`TouchControls.release_all(true)` runs on `NOTIFICATION_APPLICATION_FOCUS_OUT`,
`NOTIFICATION_APPLICATION_PAUSED`, `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, when
the tree is paused (`NOTIFICATION_PAUSED`), when the overlay is hidden or
leaves the tree, and for any `InputEventScreenTouch` with `canceled == true`.
Effect: stick -> 0; held attack / guard -> `*_released`; held technique ->
`tech_cancel` (never `tech_released`); a pending pause is dropped. The
latched edges are delivered by the next poll, so a game that is paused sees
them on resume. `DesktopInput.cancel_all()` does the same for keys, mouse and
pad, and `NOTIFICATION_UNPAUSED` re-syncs edge-only actions so the Esc that
closed the pause menu cannot pause again.

### Safe area

`UiScale.safe_insets` maps `DisplayServer.get_display_safe_area()` to
viewport units (subtracting the window position and dividing by the stretch
factor). Insets that are implausibly large for a real notch / home indicator
(a window bigger than the screen on desktop) are discarded. The layout keeps
every control inside the safe rect plus a 3 mm margin; left-handed play swaps
which side the notch inset applies to. The pause button sits in the top
corner of the usable rect; HUD, coach and menu stay inside the safe rect too.

### Settings file

`user://settings.cfg` (ConfigFile, sections `controls`, `comfort`, `debug`, `help`).
Every value is clamped on load, so a hand-edited file cannot break the layout.

| Key | Range / values | Default |
|---|---|---|
| `control_scale` | 0.8 - 1.4 | 1.0 |
| `control_opacity` | 0.3 - 1.0 | 0.8 |
| `layout_preset` | `default`, `compact`, `wide` | `default` |
| `left_handed` | bool | false |
| `strong_labels` | bool | false |
| `camera_sensitivity` | 0.3 - 2.5 | 1.0 |
| `invert_y` | bool | false |
| `screen_shake` | 0 - 1 | 1.0 |
| `flashes` | 0 - 1 | 1.0 |
| `hit_stop` | 0 - 1 | 1.0 (Settings: Weight of impact; off with reduced motion) |
| `music_volume`, `sfx_volume` | 0 - 1 | 0.9, 1.0 |
| `haptics` | bool | true |
| `reduced_motion` | bool | false |
| `slowmo_assist` | bool | false |
| `text_size` | 1.0, 1.15, 1.3 | 1.0 |
| `show_debug` | bool | false |
| `coach_hints` | bool | true (the coach turns it off when done or skipped) |

| `fight_speed` (section `assist`) | 1.0, 0.85, 0.75 | 1.0 |
| `guard_tap`, `tech_tap` (`assist`) | bool | false |
| `court`, `light` (`practice`) | `lab`/`cistern`, `dusk`/`storm` | `lab`, `dusk` |

The worn colour set is kept with the progress save (`[path] look`).

`GameSettings.current()` is the shared instance; it emits `changed` after the
panel edits it (saved 0.45 s after the last change and on close). The
presentation layer should read `screen_shake`, `flashes`, `reduced_motion`
and `slowmo_assist` from it. `show_debug` draws hit radii, the stick split,
finger roles and the live move / aim values over the HUD.

### Fight speed

`FightSpeed` (`game/ui/fight_speed.gd`) is the only writer of `Engine.time_scale`.
The simulation steps one tick per physics tick, so speed is the tick rate
(`60 * speed`) together with the same time scale: a tick stays 1/60 s of fight
time. Callers say `set_playing(on)` (a fight is on screen and not paused) and
`set_beat(k)` (slow motion on top); never write the engine's values directly.

### Pads

`Pads` (`game/ui/pads.gd`) finds the family from the vendor id, else the name.
Prompts are characters of `res://ui/art/pad_glyphs.ttf`
(`python3 tools/ui/build_pad_font.py`), a fallback of every interface font, so
`Pads.fill("Hold {guard}")` is ordinary text. Tokens: `{attack} {evade}
{guard} {tech} {cancel} {target} {pause} {dpad} {ls} {rs}`.

### Haptics

`Haptics.play("light" | "block" | "deflect" | "perfect" | "heavy" |
"lost_control" | "transform")` issues a single
`Input.vibrate_handheld(duration_ms, amplitude)` and respects the haptics
setting. Godot only exposes duration and amplitude; true Core Haptics patterns
(transient + continuous events, sharpness curves) need a native iOS plugin.
`Haptics._emit` is the one place to swap that in later. The pad's motors get the
same pulses; for a blow (`Haptics.strike`) the HUD reads its weight off the same
events (`PlayerInputHub.note_blow`, which mirrors `Impact.feel`).

### Tests and screenshots

```
tools/scripts/godot.sh --headless -s res://tests/ui/run_ui_tests.gd           # exit 0 / 1
tools/scripts/godot.sh --headless -s res://tests/ui/run_ui_tests.gd -- --only=cancel
tools/scripts/godot.sh --render -s res://tests/ui/render_hud_screenshot.gd -- --device=phone --out=/tmp/shots
```

`--device` is `phone` (2532x1170), `se` (1334x750), `ipad` (2732x2048), `ipad11`
(2360x1640) or `desktop`; `--take=` picks stills: `title,coach,fold,banner,play,aim,threat,low,intro,round,call,fight,knockout,result,lost,terms,go,trial,trialwon,lesson,lessonline,lessondone,pause,pauseduel,pauselesson,pausetrial,practice,path,settings,assist,look,about,controls,keys,pad,moves,confirm`. `--padui=xbox|playstation|nintendo|unknown` shows the prompts of a pad.
`--save=fresh|half|done` sets how far the player has come, `--still` is reduced motion, `--flat` skips the 3D court, `--lefty`, `--strong`, `--preset=`,
`--control-scale=` and `--scale=` vary the layout. In the game itself `--dpi=460`
and `--insets=141,0,141,63` (window pixels: left, top, right, bottom) pin a
device's density and safe area on a desktop.

The suites inject `InputEventScreenTouch` / `ScreenDrag` through
`Viewport.push_input`, so they run the same `_input` path as a device.

### Known limits

- Multi-touch, safe-area insets and DPI scaling are exercised synthetically;
  they still need a pass on real iPhone / iPad hardware.
- The hold-for-charge cue is visual only; the authoritative tap/hold decision
  lives with the combat rules (`CombatWorld.attack_after_startup`, the move's
  startup and `Moves.HOLD_THRESHOLD`) and the ring mirrors it.
- Gamepad auto-hide of the touch HUD only applies on mobile platforms.
