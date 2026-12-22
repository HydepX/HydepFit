"""Build offline resources from the original workbook and archives."""
import ast
import json
import re
import unicodedata
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile

from openpyxl import load_workbook

from month_two import MEDIA, NEW_EXERCISES, build_month_two
from prepare_exercise_media import prepare_library

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "Resources"
SOURCE = RES / "Sources"
ALIASES = {
    "H02": "Arm-Circles_Shoulders.gif",
    "H05": "Jumping-jack.gif",
    "C05": "Balasana-Child-Pose.gif",
    "C07": "Kneeling-Hip-Flexor-Stretch-1.webp",
}
ENGLISH_FOODS = (
    "Cooked buckwheat", "Cooked rice", "Oatmeal", "Cooked pasta", "Boiled potato",
    "Cucumber", "Tomato", "Carrot", "Apple", "Banana", "Orange", "Cooked chicken breast",
    "Cooked beef", "Chicken egg", "Salmon", "Tuna in water", "Milk 2.5%", "Cottage cheese 5%",
    "Plain yogurt", "Hard cheese", "Wheat bread", "Rye bread", "Milk chocolate", "Cookies",
    "Ice cream", "Potato chips", "Walnuts", "Unsweetened coffee", "Unsweetened tea",
    "Orange juice", "Mayonnaise", "Borscht", "Chicken soup", "Pizza", "Burger",
)
AMBIGUOUS = {
    "M12": "Две версии «Птица-собака». Приоритет у имени из Excel.",
    "M22": "Есть обычный и медленный варианты. Приоритет у имени из Excel.",
}

def normal(name):
    return re.sub(r"[^\w]|_", "", unicodedata.normalize("NFKC", name).casefold().replace("ё", "е"))

def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

def main():
    workbook = load_workbook(next(SOURCE.glob("*.xlsx")), data_only=True)
    with (
        ZipFile(next(SOURCE.glob("Hydep*.zip"))) as prototype,
        ZipFile(next(SOURCE.glob("упр*.zip"))) as archive,
        ZipFile(SOURCE / "FitnessProgramer-360.zip") as larger
    ):
        larger_sources = json.loads(larger.read("sources.json"))
        html_name = next(name for name in prototype.namelist() if name.endswith("/index.html"))
        html = prototype.read(html_name).decode()
        data = json.JSONDecoder().raw_decode(html.split("const DATA=", 1)[1])[0]
        files = {}
        for entry in archive.infolist():
            if entry.is_dir():
                continue
            name = entry.filename if entry.flag_bits & 2048 else entry.filename.encode("cp437").decode("cp866")
            name = Path(name).name
            if not name.startswith("."):
                files[name] = entry
        media = RES / "Media"
        media.mkdir(exist_ok=True)
        exercises = []
        media_inputs = {}
        report = ["# Сопоставление медиа", "", "| ID | Упражнение | Исходный файл | Основание |", "|---|---|---|---|"]
        for row in list(workbook["Библиотека"].values)[8:]:
            key, group, ru, en, muscles, _, explicit, link, status, load, weight, goal, reps, tip = row
            matches = [name for name in files if normal(Path(name).stem) in {normal(ru), normal(en)}]
            name, method = None, "Нет файла"
            if explicit in files:
                name, method = explicit, "Имя из Excel"
            elif key in ALIASES:
                name, method = ALIASES[key], "Алиас"
            elif len(matches) == 1:
                name, method = matches[0], "Нормализованное имя"
            elif len(matches) > 1:
                AMBIGUOUS[key] = "Кандидаты: " + ", ".join(matches)
            asset = data["library"].get(key, {}).get("asset")
            content = archive.read(files[name]) if name else None
            if content is None and asset:
                name, method = asset, "ID из прототипа"
                content = prototype.read(str(Path(html_name).parent / asset))
            output = key + Path(name).suffix if content is not None else None
            if output:
                if key in larger_sources:
                    source = larger_sources[key]
                    content = larger.read(source["filename"])
                    if sha256(content).hexdigest() != source["sha256"]:
                        raise ValueError(f"Unexpected bytes for source {key}")
                    method += f" · [оригинал 360×360]({source['url']})"
                media_inputs[output] = content
            exercises.append(dict(id=key, group=group, name=ru, english=en, muscles=muscles,
                                  link=link, status=status, load=load, weight=weight, goal=goal,
                                  reps=reps, tip=tip, media=output))
            report.append(f"| {key} | {ru} | {name or '—'} | {method} |")

        for key, (ru, en, link) in NEW_EXERCISES.items():
            name = MEDIA.get(key)
            output = key + ".gif" if name else None
            if name:
                media_inputs[output] = archive.read(files[name])
            exercises.append(dict(id=key, name=ru, english=en, link=link, media=output))
            method = "Архив упражнений" if name else "Текстовая инструкция"
            if link:
                method += f" · [показ]({link})"
            report.append(f"| {key} | {ru} | {name or '—'} | {method} |")

        prepare_library(media, media_inputs)
        plan_rows = list(workbook["План 30 дней"].values)
        days = {}
        for row in plan_rows[12:]:
            day, week, kind, block, order, key, name, sets, reps, weight, goal, rest, rir, actual, steps, actual_steps, link, instruction = row
            current = days.setdefault(day, dict(id=day, week=week, kind=kind, steps=steps, items=[]))
            seconds = [int(part) for part in re.findall(r"\d+", rest or "")]
            current["items"].append(dict(id=order, block=block, exerciseID=key, name=name, sets=int(sets),
                                         reps=str(reps), weight=str(weight), goal=str(goal), rest=rest,
                                         restSeconds=(sum(seconds) + len(seconds)//2)//len(seconds) if seconds else 0,
                                         rir=str(rir), instruction=instruction, link=link,
                                         sourceActualWeight=actual, sourceActualSteps=actual_steps))
        assert sorted(days) == list(range(1, 31))
        for day in days.values():
            day["items"].sort(key=lambda item: item["id"])
            assert len({item["id"] for item in day["items"]}) == len(day["items"])
        catalog = ast.literal_eval(html.split("const FOOD_CATALOG=", 1)[1].split("];", 1)[0] + "]")
        assert len(catalog) == len(ENGLISH_FOODS)
        foods = []
        for number, (name, category, kcal, *macros) in enumerate(catalog):
            foods.append(dict(id=f"catalog-{number}", name=name, category=category, kcal=kcal, english=ENGLISH_FOODS[number],
                              **dict(zip(("protein", "fat", "carbs"), macros))))
        write_json(RES / "Program.json", dict(days=list(days.values()), exercises=exercises, foods=foods,
                                              guidance=[row[0] for row in plan_rows[1:10]],
                                              secondMonth=build_month_two(exercises)))
        report += ["", "## Неоднозначности", ""] + [f"- {key}: {note}" for key, note in AMBIGUOUS.items()]
        (ROOT / "Docs" / "MEDIA_MAPPING.md").write_text("\n".join(report) + "\n", encoding="utf-8")

if __name__ == "__main__":
    main()
