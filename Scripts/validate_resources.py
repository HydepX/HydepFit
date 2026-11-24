"""Validate the generated workout bundle without Xcode."""
import json
from pathlib import Path
from zipfile import ZipFile

resources = Path(__file__).resolve().parents[1] / "Resources"
plan = json.loads((resources / "Program.json").read_text())
days = plan["days"]
assert [day["id"] for day in days] == list(range(1, 31))
assert sum(len(day["items"]) for day in days) == 168
assert sum(day["kind"].startswith("СИЛОВАЯ") for day in days) == 13
assert {day["steps"] for day in days} == {6000, 7000, 8000, 8500}
exercises = {item["id"]: item for item in plan["exercises"]}
assert len(exercises) == 37
for day in days:
    orders = [item["id"] for item in day["items"]]
    assert sorted(set(orders)) == orders
    for item in day["items"]:
        assert item["exerciseID"] in exercises or item["exerciseID"] == "—"
        assert item["sets"] > 0
        if item["rest"] == "90–120 сек":
            assert item["restSeconds"] == 105
for exercise in exercises.values():
    data = (resources / "Media" / exercise["media"]).read_bytes()
    if data.startswith((b"GIF87a", b"GIF89a")):
        width = int.from_bytes(data[6:8], "little")
        height = int.from_bytes(data[8:10], "little")
        assert width > 0 and height >= 1080, exercise["media"]
    else:
        assert exercise["id"] == "C07" and data[:4] == b"RIFF" and data[8:12] == b"WEBP"
assert len(plan["foods"]) == 35
assert all(food["english"] for food in plan["foods"])
for path in (resources / "Sources").iterdir():
    with ZipFile(path) as archive:
        assert archive.testzip() is None, path.name
        if path.name.startswith("Hydep_Fitness_v09"):
            index = next(name for name in archive.namelist() if name.endswith("/index.html"))
            html = archive.read(index).decode()
            prototype = json.JSONDecoder().raw_decode(html.split("const DATA=", 1)[1])[0]
            prototype_days = {row["day"]: row for row in prototype["plan"]}
            for day in days:
                if day["kind"].startswith("СИЛОВАЯ"):
                    legacy_ids = [item["id"] for item in prototype_days[day["id"]]["items"]]
                    assert [item["exerciseID"] for item in day["items"]] == legacy_ids, day["id"]
print("Validated 30 days, 168 rows, 37 exercise media files, 35 products and the source archives.")
