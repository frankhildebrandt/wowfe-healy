"""Run isolated Lua specs under the same Lua 5.1 language version as WoW."""
from pathlib import Path
import os
import sys

try:
    from lupa.lua51 import LuaRuntime
except ImportError:
    sys.exit("Test dependency missing: python3 -m pip install lupa")

root = Path(__file__).resolve().parent.parent
os.chdir(root)
specs = sorted((root / "tests").glob("*_spec.lua"))
if not specs:
    sys.exit("No Lua specs found")
for spec in specs:
    print(f"Running {spec.name}", flush=True)
    LuaRuntime().execute(spec.read_text())
