# Sound tools

SnapRacers' effects and loops are made by the Python synthesizer here. The music made in Acidulous has its song projects in [music-src](music-src/).

- `synth.py` has the building blocks, like oscillators, noise, envelopes, filters, a small reverb and writing WAV and Ogg files.
- `engines.py` makes the engines. Each one has three loops, made at low and high revs on the throttle and middling revs off it, which the game fades between as it runs through pretend gears (`scripts/audio/engine_sound.gd`). An engine is a pulse for each time a cylinder fires, each one ringing the exhaust like a bell, and the number of cylinders, how evenly they fire, how they miss or pop and how the exhaust rings make a diesel sound different from a V8.
- `effects.py` makes the other sound effects. The loops (tire squeal, wind and so on) wrap around from the end to the start without a click. Boosts come in a few of each size, which the game picks from and pitches at random.
- `engine_demo.py` plays the engines, wind and boosts the way the game does, into a folder you name, for listening to.
- `music.py` has the original tracker arrangements and instruments.
- `make_sounds.py` writes the effects and loops into `sound`.
- `inst_demo.py` plays each cup's flavour instrument (clavinet, banjo, timpani, choir and so on) on a short phrase over a light beat, as `inst_*.ogg` in a folder you name.

It needs numpy and scipy. `uv` fetches them.

```
uv run --with numpy --with scipy tools/sound/make_sounds.py
uv run --with numpy --with scipy tools/sound/make_sounds.py fx/crash
```

The first makes all the effects and loops and the second makes only the crash sound. The finished files are in the repository, so building the game doesn't need any of this.

Open the matching song zip in Acidulous to edit a tune. Export it as a full-file loop in stereo 32 kHz Ogg Vorbis (quality 3) with the same name under `sound/music/`.

After making a new sound, run the Godot import (`tools/run-tests.sh` does it first thing). A new loop needs `edit/loop_mode=2` in its `.wav.import` file, and a new tune `loop=true` in its `.ogg.import`, and then another import. `tests/sound_test.gd` checks they're all there and all loop.
