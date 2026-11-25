"""
HA Config.json for the Scriptable phone scripts (phone/scriptable): the numbers they need from
config/rules.json and their words from locales/en.json, so neither is written into the scripts.

    python3 phone/make_config.py > "HA Config.json"
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def make() -> dict:
    rules = json.loads((ROOT / "config" / "rules.json").read_text(encoding="utf-8"))
    words = json.loads((ROOT / "locales" / "en.json").read_text(encoding="utf-8"))
    m = rules["match"]
    return {
        "about": "Made by phone/make_config.py from config/rules.json and locales/en.json. Do not edit.",
        "words": words["phone"],
        "care_labels": words["care_actions"],
        "outcomes": words["outcomes"],
        "mood_names": words["wellbeing"]["mood_names"],
        "rules": {
            "day_start_hour": rules["day_start_hour"],
            "match": {k: m[k] for k in ("default_duration_minutes", "min_win_minutes", "warmup_minutes",
                                        "energy_length", "long_match_max_minutes")},
            "care_points": rules["care_points"],
            "care_aliases": rules.get("care_aliases", {}),
            "care_manual": rules.get("care_manual", []),
            "phone": {k: v for k, v in rules["phone"].items() if not k.startswith("_")},
            "care_cap_exempt": rules.get("care_cap_exempt", []),
        },
    }


if __name__ == "__main__":
    sys.stdout.write(json.dumps(make(), ensure_ascii=False, indent=2) + "\n")
