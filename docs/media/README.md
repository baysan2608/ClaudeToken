# Media (real renders of the current build)

Recorded with Godot's movie writer from the actual game, driven through the real input path by `game/actors/autoplay.gd`
(`--autoplay=flagship` and `--autoplay=show_<element>`; choreographies in `game/actors/showcase_*.gd`).
Rendered on CPU (Mesa lavapipe, Mobile renderer) at 1280×720/592, 30 fps: lighting and shadow quality on a real iPhone will differ.

| File | Shows |
|---|---|
| `flagship.mp4` | Rival throws stone → magma grip → molten → pour lava wave → rival draws heat → rock; heavy stone sidestepped; rock reused |
| `earth.mp4` | stone shot, heavy heave, too-heavy boulder, seize/aim/throw, earth wall block, perfect-guard redirects |
| `water.mp4` | draw from pool, stream, lash, water shield vs flares (steam), ice lance shatter, melt to puddle |
| `air.mp4` | palm gust, gust deflecting a stone, cyclone push, air dash, updraft onto the high ledge, glide |
| `fire.mp4` | flare jab, blaze, magma melt + pour, heat draw, vent, lightning conducting through the pool |

**A film of the game as it is today**: `tools/film/make_film.py draw`, then `tools/film/make_film.py cut build/film/film.mp4`. The scenes, their
seconds and the captions stand in `tools/film/film.json`: every rival, every element, lava, lightning and breaking stone in 40 seconds, with the
sound the game made and its own music. Without a graphics card a picture takes about 3 seconds, the whole film about an hour.
