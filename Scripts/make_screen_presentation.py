"""Create a landscape photo presentation from the iOS simulator screenshots."""

import argparse
import re
from pathlib import Path

from reportlab.lib.colors import HexColor
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas

SLIDES = [
    ("День 1 · План и прогресс", "Счётчик показывает, сколько упражнений и подходов выполнено и сколько ещё предстоит.", [
        (1, "Расписание"), (2, "План дня"), (16, "После первого подхода"),
    ]),
    ("День 1 · Упражнение и отдых", "Индикатор обновляется по сохранённым подходам и остаётся виден во время отдыха.", [
        (3, "Упражнение"), (4, "Ручной отдых"), (13, "Автоматический отдых"),
    ]),
    ("День 1 · Запись подхода", "Выбери значения из диапазона упражнения или введи свои.", [
        (31, "Вес по программе"), (30, "Время по программе"), (17, "Ручной ввод"),
    ]),
    ("День 1 · Редактирование", "Сохранённый подход можно изменить или удалить. Прогресс пересчитается.", [
        (18, "Редактирование плана"), (32, "Удаление подхода"),
    ]),
    ("День 1 · Итог и история", "Пропущенные подходы видны в остатке даже после сохранения тренировки.", [
        (14, "Завершение тренировки"), (28, "Календарь и история"), (15, "История подходов"),
    ]),
    ("Питание · Дневник", "Поиск продукта, размер порции и редактирование записи в дневнике.", [
        (5, "Дневник питания"), (6, "Добавление еды"), (19, "Редактирование записи"),
    ]),
    ("Питание · Каталог", "Свои продукты, пищевая ценность и избранное.", [
        (10, "Каталог продуктов"), (20, "Новый продукт"), (21, "Редактирование продукта"),
    ]),
    ("Прогресс · Профиль, вес и замеры", "Настройки расчёта калорий и история физических показателей.", [
        (7, "Мой прогресс"), (27, "Вес и замеры"),
    ]),
    ("Прогресс · Редактирование записей", "У каждой записи веса и замеров можно обновить дату и значения.", [
        (22, "Редактирование веса"), (23, "Редактирование замеров"),
    ]),
    ("Настройки · Тренировки и внешний вид", "Звук, вибрация, время локального напоминания и оформление приложения.", [
        (8, "Настройки"), (24, "Время напоминания"), (11, "Светлая тема"),
    ]),
    ("Настройки · Питание", "Пользователь задаёт названия приёмов пищи и цели для белков, жиров и углеводов.", [
        (9, "Приёмы пищи"), (25, "Цели по БЖУ"),
    ]),
    ("Настройки · Данные", "Локальные записи можно экспортировать, восстановить или удалить.", [
        (26, "Резервная копия"), (12, "Конфиденциальность"),
    ]),
]

WIDTH, HEIGHT = 1024, 576
MARGIN = 48
FONT_DIRECTORY = Path("/usr/share/fonts/truetype/dejavu")


def find_screens(directory: Path) -> dict[int, Path]:
    screens = {}
    for path in sorted(directory.glob("*.png")):
        match = re.match(r"^(\d{2})-", path.name)
        if match:
            number = int(match[1])
            if number in screens:
                raise SystemExit(f"Duplicate screenshot number {number}")
            screens[number] = path
    required = {number for _, _, photos in SLIDES for number, _ in photos}
    missing = sorted(required - screens.keys())
    if missing:
        raise SystemExit(f"Missing screenshots: {missing}")
    return screens


def build(directory: Path, output: Path) -> None:
    screens = find_screens(directory)
    pdfmetrics.registerFont(TTFont("Body", str(FONT_DIRECTORY / "DejaVuSans.ttf")))
    pdfmetrics.registerFont(TTFont("Heading", str(FONT_DIRECTORY / "DejaVuSans-Bold.ttf")))
    output.parent.mkdir(parents=True, exist_ok=True)
    deck = Canvas(str(output), pagesize=(WIDTH, HEIGHT), pageCompression=1)
    deck.setTitle("HYDEP Fitness 1.2 — фотопрезентация экранов")
    deck.setSubject("Экраны iPhone и тренировка первого дня")
    for page, (title, subtitle, photos) in enumerate(SLIDES, start=1):
        deck.setFillColor(HexColor("#090a0b"))
        deck.rect(0, 0, WIDTH, HEIGHT, fill=1, stroke=0)
        deck.setFillColor(HexColor("#76cbb8"))
        deck.setFont("Heading", 11)
        deck.drawString(MARGIN, HEIGHT - 37, "HYDEP FITNESS 1.2")
        deck.setFillColor(HexColor("#f5f6f6"))
        deck.setFont("Heading", 26)
        deck.drawString(MARGIN, HEIGHT - 73, title)
        deck.setFillColor(HexColor("#a9b2b3"))
        deck.setFont("Body", 12)
        deck.drawString(MARGIN, HEIGHT - 97, subtitle)

        gap = 32
        card_width = 249
        photo_bottom = 82
        photo_height = 364
        starting_x = (WIDTH - len(photos) * card_width - (len(photos) - 1) * gap) / 2
        for index, (number, label) in enumerate(photos):
            x = starting_x + index * (card_width + gap)
            photo = ImageReader(str(screens[number]))
            pixel_width, pixel_height = photo.getSize()
            photo_width = photo_height * pixel_width / pixel_height
            center_x = x + card_width / 2
            deck.setFillColor(HexColor("#1c1e20"))
            deck.roundRect(x, 46, card_width, 416, 17, fill=1, stroke=0)
            deck.drawImage(photo, center_x - photo_width / 2, photo_bottom, width=photo_width, height=photo_height)
            deck.setFillColor(HexColor("#f5f6f6"))
            deck.setFont("Heading", 12)
            deck.drawCentredString(center_x, 59, label)

        deck.setFillColor(HexColor("#a9b2b3"))
        deck.setFont("Body", 10)
        deck.drawString(MARGIN, 20, "Снимки iPhone Simulator")
        deck.drawRightString(WIDTH - MARGIN, 20, f"{page} / {len(SLIDES)}")
        deck.showPage()
    deck.save()
    print(f"Wrote {len(SLIDES)} slides covering {sum(len(photos) for _, _, photos in SLIDES)} screenshots to {output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("screenshots", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    build(args.screenshots, args.output)
