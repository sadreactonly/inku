"""Compatibility entry point for existing SDK checkouts."""
import os
from pathlib import Path
import sys

launcher = Path(__file__).resolve().parents[2] / "ink"
os.execv(launcher, [str(launcher), *sys.argv[1:]])
