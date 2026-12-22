"""Validate the generated workout bundle without Xcode."""
import json
from hashlib import sha256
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
assert len(exercises) == len(plan["exercises"]) == 50
# Pin all workbook rows, foods, guidance and original exercise metadata, including order.
original = {key: plan[key] for key in ("days", "foods", "guidance")}
original["exercises"] = plan["exercises"][:37]
digest = sha256(json.dumps(original, ensure_ascii=False, sort_keys=True).encode()).hexdigest()
assert digest == "f94e52a40ecb78f6410ab3f7e99b8a19a4ec985f0238fc3f0e3820ae1b2200e8"
for day in days:
    orders = [item["id"] for item in day["items"]]
    assert sorted(set(orders)) == orders
    for item in day["items"]:
        assert item["exerciseID"] in exercises or item["exerciseID"] == "—"
        assert item["sets"] > 0
        if item["rest"] == "90–120 сек":
            assert item["restSeconds"] == 105
second = plan["secondMonth"]["days"]
assert [day["id"] for day in second] == list(range(31, 61))
assert sum(len(day["items"]) for day in second) == 250
schedule = {
    "СИЛОВАЯ A": [1, 8, 15, 22, 29],
    "СИЛОВАЯ B": [3, 10, 17, 24],
    "СИЛОВАЯ C": [5, 12, 19, 26],
    "ХОДЬБА": [2, 6, 9, 13, 16, 20, 23, 27, 30],
    "ВОССТАНОВЛЕНИЕ": [4, 11, 18, 25],
    "ОТДЫХ": [7, 14, 21, 28],
}
for kind, numbers in schedule.items():
    assert [day["id"] - 30 for day in second if day["kind"] == kind] == numbers

# Exercise, regular sets, reps and timer seconds, independent of the generator.
expected = {
    "A": [("M01", 3, "8–12", 105), ("M25", 3, "8–12", 105), ("M26", 3, "8–12/сторона", 105),
          ("M23", 2, "10–15", 75), ("M27", 2, "8/сторона", 53), ("M20", 2, "8–12", 53)],
    "B": [("M08", 3, "8–12", 105), ("M10", 2, "8–12", 105), ("M09", 2, "8–10/нога", 105),
          ("M24", 2, "8–12", 75), ("M17", 2, "10–15", 75), ("M12", 2, "8/сторона", 53),
          ("M28", 2, "8/сторона", 53)],
    "C": [("M15", 2, "8–12/нога", 105), ("M03", 3, "8–12", 105), ("M02", 2, "8–12", 105),
          ("M11", 2, "12–15", 75), ("M18", 2, "10–12", 75), ("M29", 2, "8/сторона", 53),
          ("M06", 2, "8/сторона", 53)],
}
for number, day in enumerate(second, 1):
    rows = day["items"]
    assert day["week"] == 1 + (number - 1) // 7 and day["steps"] is None
    assert [row["id"] for row in rows] == list(range(1, len(rows) + 1))
    for row in rows:
        assert row["instruction"] and row["sets"] > 0
        assert row["sourceActualWeight"] is None and row["sourceActualSteps"] is None
        assert row["weight"] in {"—", "комфортный вес"}
    if not day["kind"].startswith("СИЛОВАЯ"):
        assert len(rows) == 1 and rows[0]["exerciseID"] == "—"
        if day["kind"] == "ХОДЬБА":
            assert rows[0]["reps"] == "30–40 мин"
        continue
    assert all(row["exerciseID"] in exercises for row in rows)
    key = day["kind"][-1]
    assert day["focus"]
    assert [r["exerciseID"] for r in rows[:2]] == ["H07", "H08"]
    assert rows[0]["reps"] == "3–4 мин"
    assert rows[6]["block"] == "Разминочный подход" and rows[6]["exerciseID"] == expected[key][0][0]
    main = [r for r in rows if r["block"] == "Основное"]
    assert [(r["exerciseID"], r["sets"], r["reps"], r["restSeconds"]) for r in main] == [
        (k, 2 if 22 <= number <= 28 else sets, reps, rest) for k, sets, reps, rest in expected[key]
    ]
    cooldown = [r["exerciseID"] for r in rows if r["block"] == "Заминка"]
    assert cooldown == ["C10"] + {"A": ["C04", "C01", "C02"], "B": ["C03", "C08", "C07"],
                                  "C": ["C05", "C09", "C06", "C01"]}[key]

assert sum(bool(e["media"]) for e in exercises.values()) == 39
for exercise in exercises.values():
    if not exercise["media"]:
        assert exercise["id"] == "C10" or exercise["link"].startswith("https://")
        continue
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
print("Validated 2 × 30 days, 168 + 250 rows, 50 movements, 39 media files, 35 products and source archives.")
