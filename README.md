# HYDEP Fitness

Офлайн-приложение для iPhone с русским интерфейсом. План тренировок берётся из исходного Excel. Дневник, профиль, настройки и тренировки сохраняются локально через SwiftData. Интерфейс основан на макете HYDEP Fitness HTML v0.9. Прогресс дня показывает выполненные и оставшиеся упражнения и подходы.

## Сборка на macOS

Требуются Xcode 16.4, доступный iOS Simulator и XcodeGen. Минимальная версия iOS — 17.0. Идентификатор приложения — `com.hydepx.hydepfitness`.

```bash
brew install xcodegen
python3 Scripts/validate_resources.py
xcodegen generate
open HYDEPFitness.xcodeproj
```

Выберите схему **HYDEPFitness** и доступный iPhone. Выполните Run для запуска и Test для XCTest и XCUITest. Названия установленных симуляторов можно посмотреть командой `xcrun simctl list devices available`.

При изменении материалов запустите импорт из корня репозитория. Для подготовки GIF нужен FFmpeg с ffprobe и libwebp.

```bash
brew install ffmpeg
python3 -m pip install openpyxl==3.1.5
python3 Scripts/import_sources.py
python3 Scripts/validate_resources.py
```

## IPA и AltStore

Workflow **iOS** запускается на push, pull request и вручную. После успешных тестов он собирает устройство с отключённой подписью и упаковывает исполняемый `.app` в `Payload/HYDEPFitness.app`. Скачайте артефакт **HYDEPFitness-IPA** в соответствующем запуске Actions. Артефакт **HYDEP-Fitness-Screens-PDF** содержит фотопрезентацию экранов с тренировкой первого дня. При push тега `v*` workflow также прикладывает IPA к GitHub Release.

1. Установите AltStore Classic на iPhone с помощью AltServer и следуйте инструкциям AltStore по включению режима разработчика и доверию профилю, если iOS их запросит.
2. Распакуйте контейнер артефакта Actions. Откройте файл `HYDEPFitness.ipa` в AltStore через **My Apps → +**. AltStore подпишет приложение вашей учётной записью Apple.
3. При бесплатной учётной записи подпись обычно требует обновления каждые семь дней. iOS ограничивает количество активных приложений, установленных с бесплатной учётной записью. Для обновления используйте AltServer согласно инструкциям AltStore.

Подпись и установка требуют подходящей учётной записи Apple и физического iPhone. В репозитории нет сертификатов, профилей и паролей. Установка через AltStore ещё не проверена.

## Резервные копии

В настройках выберите «Экспортировать в Файлы» или «Восстановить из файла». При восстановлении приложение показывает сводку и запрашивает подтверждение. Перед заменой базы оно записывает защитную копию в локальный каталог Application Support. Можно импортировать JSON из нативного приложения или из прототипа HTML v0.9.

[Аудит источников](Docs/SOURCE_AUDIT.md) · [Привязки медиа](Docs/MEDIA_MAPPING.md) · [Состояние реализации](Docs/IMPLEMENTATION_STATUS.md)
