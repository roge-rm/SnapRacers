#!/usr/bin/env python3
"""Makes the sound effects and engine and environment loops in sound/.

The effects are built in effects.py from the building blocks in synth.py.
The files are kept in the repository, so building the game doesn't need
this. Run it again after changing a sound:

  uv run --with numpy --with scipy tools/sound/make_sounds.py [names...]

With names such as "fx/crash" it only makes those. Effects are 16 bit WAV,
which Godot squeezes down when it imports them.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "sound")


def main():
    only = set(sys.argv[1:])
    if any(name.startswith("music/") for name in only):
        sys.exit("Export music from Acidulous. See tools/sound/README.md.")

    import effects
    from synth import write_wav

    for name, (samples, _loop) in effects.make_all().items():
        if not only or name in only:
            write_wav(os.path.join(OUT, name + ".wav"), samples)
            print("made", name)


if __name__ == "__main__":
    main()
