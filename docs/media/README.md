# Media (drawn by the game as it is)

`film.mp4`: 66 seconds, 1280x592, 30 pictures a second, every picture drawn by the game itself with the sound it made and its own music. Nothing is retouched.
The scenes, their seconds and the captions stand in `tools/film/film.json`.

| Part | Shows |
|---|---|
| Opening | the main menu, Practice, the choice of colours |
| Earth | a wall torn out of the floor; a wall of the court that breaks into its blocks; jars and lamps that answer a blow; a knockout |
| Water | a stream out of the pool; a whirl that becomes a waterspout; ice one walks on; water that bursts on a body |
| Fire | fire taken out of the kilns; a stone melted and poured; lightning; a whirl that burns; a stone caught and sent back as lava |
| Air | the dash, the lift, the glide; riding on stone, water and fire |
| People | Mason, Tide, Ember, Vane, the Warden |
| The Quiet Hour | a court to explore, a rival who waits for the bow |

The pictures beside it are stills of the same film.

**Making it again**: `tools/film/make_film.py draw`, then `tools/film/make_film.py cut build/film/film.mp4`. Without a graphics card a picture takes about
3 seconds, the whole film about an hour and a half.

Drawn on the processor (Mesa lavapipe, Mobile renderer, quality 2). On an iPhone or iPad the light and the shadows may differ a little; frame rate cannot be judged from it.
