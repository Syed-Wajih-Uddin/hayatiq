import sys
from pathlib import Path

# let the tests import the service modules (config, triage, report, ...)
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
