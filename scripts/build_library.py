#!/usr/bin/env python3
"""Convert free-exercise-db into the bundled LiftCore exercise library.

Source: https://github.com/yuhonas/free-exercise-db (Unlicense / public domain)

Output: Resources/ExerciseLibrary/exercises.json

Each entry gets:
  - a stable slug id
  - spoken aliases (abbreviations, common gym names, punctuation variants)
  - a rep-detection profile chosen from equipment + mechanic + muscle group
  - a default rep range and weight increment appropriate to the movement
"""
import json
import re
import sys
import urllib.request
from pathlib import Path

SOURCE = "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/dist/exercises.json"
OUT = Path(__file__).resolve().parent.parent / "Resources" / "ExerciseLibrary" / "exercises.json"

# Equipment in the source -> our simplified vocabulary.
EQUIPMENT = {
    "barbell": "barbell",
    "dumbbell": "dumbbell",
    "cable": "cable",
    "machine": "machine",
    "body only": "bodyweight",
    "kettlebells": "kettlebell",
    "bands": "band",
    "medicine ball": "other",
    "exercise ball": "other",
    "foam roll": "other",
    "e-z curl bar": "barbell",
    "other": "other",
    None: "other",
}

# Muscle -> body region.
LOWER = {"quadriceps", "hamstrings", "glutes", "calves", "adductors", "abductors"}
CORE = {"abdominals", "lower back"}

# Abbreviations people actually say in a gym.
ABBREV = {
    "romanian deadlift": ["rdl"],
    "overhead press": ["ohp"],
    "barbell deadlift": ["deadlift", "dl"],
    "bench press": ["bench"],
    "barbell squat": ["squat"],
    "front squat": ["front squat"],
    "pullups": ["pull up", "pullup", "chin up"],
    "pushups": ["push up", "pushup"],
    "lat pulldown": ["pulldown", "lat pull down"],
    "leg press": ["leg press"],
    "good morning": ["good mornings"],
    "bent over row": ["bb row", "barbell row"],
    "incline bench press": ["incline bench", "incline press"],
    "decline bench press": ["decline bench"],
    "military press": ["military"],
    "hip thrust": ["hip thrusts"],
    "face pull": ["face pulls"],
    "tricep extension": ["tricep extensions", "skull crusher"],
    "bicep curl": ["curl", "curls"],
}

WORD_SUBS = [
    ("dumbbell", "db"),
    ("barbell", "bb"),
    ("ez-bar", "ez bar"),
    ("e-z", "ez"),
]


def slugify(name: str) -> str:
    s = name.lower()
    s = re.sub(r"[^a-z0-9]+", "-", s)
    return s.strip("-")


def body_region(primary):
    muscles = set(m.lower() for m in primary or [])
    if muscles & LOWER:
        return "lower"
    if muscles & CORE:
        return "core"
    return "upper"


def rep_profile(equipment, mechanic, primary, name):
    """Rep cadence varies a lot by movement; these drive the detector."""
    lname = name.lower()
    muscles = set(m.lower() for m in primary or [])

    # Calves / abs: short, fast, low-amplitude reps.
    if "calves" in muscles or "calf" in lname:
        return {"primaryAxis": "vertical", "freqLow": 0.3, "freqHigh": 4.0,
                "minRepDuration": 0.5, "maxRepDuration": 4.0,
                "amplitudeFloor": 0.10, "setEndSilence": 2.5}
    if muscles & CORE:
        return {"primaryAxis": "vertical", "freqLow": 0.2, "freqHigh": 3.5,
                "minRepDuration": 0.8, "maxRepDuration": 6.0,
                "amplitudeFloor": 0.12, "setEndSilence": 3.0}

    # Heavy compound hinges/squats: slow, large amplitude.
    if "deadlift" in lname or "squat" in lname or "clean" in lname or "snatch" in lname:
        return {"primaryAxis": "vertical", "freqLow": 0.1, "freqHigh": 2.0,
                "minRepDuration": 1.5, "maxRepDuration": 10.0,
                "amplitudeFloor": 0.15, "setEndSilence": 3.0}

    # Isolation work: moderate.
    if mechanic == "isolation":
        return {"primaryAxis": "vertical", "freqLow": 0.2, "freqHigh": 3.5,
                "minRepDuration": 0.7, "maxRepDuration": 6.0,
                "amplitudeFloor": 0.12, "setEndSilence": 2.5}

    return {"primaryAxis": "vertical", "freqLow": 0.15, "freqHigh": 3.0,
            "minRepDuration": 1.0, "maxRepDuration": 8.0,
            "amplitudeFloor": 0.15, "setEndSilence": 3.0}


def rep_range(mechanic, equipment, primary, name):
    lname = name.lower()
    muscles = set(m.lower() for m in primary or [])
    # Named heavy compounds win over muscle-group rules: a deadlift lists
    # "lower back" as a primary mover but is not a 20-rep core movement.
    if "deadlift" in lname:
        return 3, 6
    if "squat" in lname and equipment == "barbell":
        return 5, 8
    if "calves" in muscles:
        return 12, 20
    if muscles & CORE:
        return 10, 20
    if mechanic == "isolation":
        return 8, 12
    if mechanic == "compound":
        return 6, 10
    return 8, 12


def increment(equipment, mechanic, name):
    lname = name.lower()
    if equipment == "barbell":
        if "deadlift" in lname or "squat" in lname:
            return 10.0
        return 5.0
    if equipment == "dumbbell":
        return 5.0
    if equipment in ("cable", "machine"):
        return 5.0
    if equipment == "bodyweight":
        return 2.5
    return 5.0


def aliases_for(name: str) -> list:
    lname = name.lower()
    out = set()

    for key, vals in ABBREV.items():
        if key in lname:
            out.update(vals)

    # "Barbell Bench Press" -> "bb bench press"
    for full, short in WORD_SUBS:
        if full in lname:
            out.add(lname.replace(full, short))

    # Drop a leading equipment word: "Barbell Curl" -> "curl"
    for lead in ("barbell ", "dumbbell ", "cable ", "machine ", "smith machine "):
        if lname.startswith(lead):
            out.add(lname[len(lead):])

    # Punctuation-free variant for dictation.
    stripped = re.sub(r"[^a-z0-9 ]+", "", lname).strip()
    if stripped and stripped != lname:
        out.add(stripped)

    out.discard(lname)
    return sorted(a for a in out if len(a) >= 2)


def main():
    raw = sys.argv[1] if len(sys.argv) > 1 else None
    if raw:
        data = json.loads(Path(raw).read_text())
    else:
        with urllib.request.urlopen(SOURCE, timeout=60) as r:
            data = json.loads(r.read())

    seen = set()
    out = []
    for e in data:
        name = e.get("name")
        if not name:
            continue
        sid = slugify(name)
        if sid in seen:
            continue
        seen.add(sid)

        equipment = EQUIPMENT.get(e.get("equipment"), "other")
        mechanic = e.get("mechanic")
        primary = e.get("primaryMuscles") or []
        low, high = rep_range(mechanic, equipment, primary, name)

        out.append({
            "id": sid,
            "name": name,
            "aliases": aliases_for(name),
            "equipment": equipment,
            "primaryMuscles": [m.lower() for m in primary],
            "bodyRegion": body_region(primary),
            "repProfile": rep_profile(equipment, mechanic, primary, name),
            "defaultRepRangeLow": low,
            "defaultRepRangeHigh": high,
            "defaultIncrement": increment(equipment, mechanic, name),
        })

    out.sort(key=lambda x: x["name"])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, indent=0, separators=(",", ":")))
    print(f"wrote {len(out)} exercises to {OUT} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
