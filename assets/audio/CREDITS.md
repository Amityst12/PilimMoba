# Where the sounds come from

The game's sounds are made by the scripts in `tools/` (`gen_sfx.py`, `mix_sfx.py`, `gen_music.py`, `pack_sfx.py`).
`pack_sfx.py` also uses real recordings. The ones it needs are kept in `tools/sfx_src/`.
All of them are **CC0 (public domain)**: free to use, change and share, no credit required. Thank you anyway!

| Recordings | Made by | Address |
|---|---|---|
| 75 CC0 breaking / falling / hit SFX | rubberduck | https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx |
| 80 CC0 RPG SFX | rubberduck | https://opengameart.org/content/80-cc0-rpg-sfx |
| 100 CC0 metal and wood SFX | rubberduck | https://opengameart.org/content/100-cc0-metal-and-wood-sfx |
| 100 CC0 SFX | rubberduck | https://opengameart.org/content/100-cc0-sfx |
| 50 RPG sound effects | Kenney | https://opengameart.org/content/50-rpg-sound-effects |
| RPG Sound Pack | artisticdude | https://opengameart.org/content/rpg-sound-pack |
| Ducks (sound 0276) | Denis Chardonnet / BigSoundBank | https://bigsoundbank.com/ducks-s0276.html |
| Elephant voice - trumpeting | தகவலுழவன் | https://commons.wikimedia.org/wiki/File:Elephant_voice_-_trumpeting.ogg |

DuckDuck's battle cry (`tools/sfx_src/report.ogg`) is nobody's real voice: it was spoken by the built-in voice of the
speech model [Chatterbox](https://github.com/resemble-ai/chatterbox) (MIT licence) and turned into a monster by `pack_sfx.py`.

The announcer (`tools/sfx_src/announcer/`, finished by `tools/pack_announcer.py`) is nobody's real voice either: the same
built-in voice of Chatterbox spoke the lines. No real person was recorded or imitated.
