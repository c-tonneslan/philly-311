import sys
from pathlib import Path

# Make ingest/*.py importable as plain modules (e.g. `import build_db`).
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "ingest"))
