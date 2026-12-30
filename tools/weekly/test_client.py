"""Run with heavy build python3 tools/weekly/test_client.py from the project root."""
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

base = Path("build/creations").resolve()
base.mkdir(parents=True, exist_ok=True)
with TemporaryDirectory(dir=base, prefix="weekly-client-") as profile:
    clock = Path(profile, "clock")
    clock.write_text("1798761600")
    with subprocess.Popen([sys.executable, "-B", "tools/weekly/weekly.py", "--port", "0",
                           "--db", str(Path(profile, "test.sqlite")), "--clock-file", str(clock)],
                          stdout=subprocess.PIPE, text=True) as server:
        try:
            address = server.stdout.readline().strip().removeprefix("Listening on ")
            if not address.startswith("127.0.0.1:"):
                sys.exit("Couldn't start the test server")
            result = subprocess.run(["tools/godot/Godot_v4.7.2-stable_linux.x86_64", "--headless",
                                     "--path", ".", "res://tests/weekly_client_test.tscn", "--",
                                     f"http://{address}/weekly/", str(clock)], timeout=65,
                                    env=dict(os.environ, XDG_DATA_HOME=profile))
            sys.exit(result.returncode)
        finally:
            server.terminate()
