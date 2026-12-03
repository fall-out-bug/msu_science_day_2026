# Ночь открытий: приключение в обсерватории

Настольная игра на Godot 4.7.2 Standard и GDScript. Вместе с Никой игрок
находит галактики на карте, размечает снимки, исправляет старые метки,
сравнивает результаты и собирает свою свёрточную сеть. После итоговой
проверки можно исследовать звёздное небо. Управление мышью и клавиатурой.
Прогресс хранится локально в `user://campaign.json`.

## Подготовка и запуск

Выполняйте команды из корня полного репозитория. Нужен
[Godot 4.7.2 Standard][godot]. В примерах `godot` — исполняемый файл движка
в `PATH`. На macOS можно подставить полный путь к
`Godot.app/Contents/MacOS/Godot`. Для подготовки ресурсов нужны Python 3
и `node` в `PATH`. Node читает исходные карточки открытий при подготовке
атласа. Готовая игра работает офлайн и запускается без Python и Node.

```sh
python3 game/godot/prepare_assets.py
python3 game/godot/prepare_sky.py
godot --headless --path game/godot --editor --import
godot --path game/godot
```

Скрипты собирают ресурсы из исходников репозитория. Научные данные
попадают в `game/godot/assets/generated/`, атлас — в его подкаталог `sky/`.
Ресурсы и кэш импорта `game/godot/.godot/` игнорируются Git. В чистой копии
репозитория и после удаления этих каталогов повторите подготовку и импорт.

## Журнал для стендиста

На стендовом Mac откройте в Finder `Night of Discoveries.app` (если получили ZIP,
сначала распакуйте его). Перед передачей места следующему ребёнку вернитесь
в комнату и нажмите «Новая смена». Кнопка «В комнату» отменяет этот выбор.
После «Начать заново» игра заменяет сохранённый прогресс, и вернуться
к прежней смене из игры уже нельзя. Чтобы сравнить итоги двух завершённых смен, выгрузите
журнал после второй. В файле JSON у каждой смены в списке `sessions` найдите
последнее событие `result_opened` с `detail.scope` равным `final`.
`detail.correct` и `detail.total` показывают, сколько итоговых снимков верно
распознала модель и сколько их было всего. Оценивать ребёнка по этому счёту
нельзя. [Как объяснить результат](../../designlab/galaxy-shift/FACILITATOR.md#как-объяснить-обучение-и-результат)

Откройте «О проекте → Для стендиста: журнал смены». Там указаны число смен,
потери событий и состояние хранения. Кнопка «Выгрузить JSON» открывает
стандартный диалог сохранения файла. Выгрузка включает текущую и прежние
смены, которые ещё хранятся на устройстве. При открытии сохранения старой версии
игра восстанавливает собранные снимки и метки. Если в сохранении нет идентификатора
журнала, для продолжения создаётся отдельная запись. Поэтому по числу записей
в журнале после обновления нельзя точно определить число посетителей.

Журнал записывает игровые действия, например сбор снимка, запрос подсказки,
выбор метки или запуск проверки сети. Игра хранит его отдельно от прогресса
в `user://session-journal.json` и не отправляет по сети. Имена, контакты,
пути к файлам и свободный текст в журнал не попадают. Формат выгрузки
сохраняет последовательность событий, версию игры и научного протокола.
Канал записей настольной игры — `desktop`.

«Новая смена» после подтверждения создаёт новый идентификатор. В журнале
хранятся до 20 смен, 2000 событий и 1 МиБ данных. При переполнении
удаляются старейшие записи. Если хранилище недоступно, игра продолжается,
а журнал можно выгрузить из памяти до закрытия приложения.

## Проверки данных и игрового маршрута

```sh
python3 game/godot/check_data.py
python3 game/godot/check_sky.py
godot --headless --path game/godot --script res://check_campaign.gd
godot --headless --path game/godot --script res://check_sky_scene.gd
godot --headless --path game/godot --script res://check_journal.gd
```

Первые две команды заново собирают пакеты во временных каталогах и сверяют
покрытие и содержимое с исходными данными. Проверки кампании и карты в Godot
используют уже подготовленные и импортированные ресурсы. `check_journal.gd`
проверяет формат журнала, ограничения объёма и восстановление после ошибки записи.

Проверки сцены подают события ввода на видимые элементы. Для каждого
нового маршрута используйте свой файл сохранения. Пара `stop-map` и
`resume-map` использует один файл и два отдельных запуска движка.
Для проверки мышью нужен графический сеанс с окном 1280 × 720.
Сценарий `resource-recovery` проверяет, что при отсутствии научного пакета
или повреждении атласа игра показывает ошибку, а после восстановления
файлов повторно читает их и открывает смену с прежним прогрессом.

```sh
checkpoints="$(mktemp -d)"
godot --headless --path game/godot --script res://check_scene.gd -- keyboard --checkpoint="$checkpoints/keyboard.json"
godot --path game/godot --script res://check_scene.gd -- mouse --checkpoint="$checkpoints/mouse.json"
godot --headless --path game/godot --script res://check_scene.gd -- stop-map --checkpoint="$checkpoints/map.json"
godot --headless --path game/godot --script res://check_scene.gd -- resume-map --checkpoint="$checkpoints/map.json"
godot --headless --path game/godot --script res://check_scene.gd -- zero --checkpoint="$checkpoints/zero.json"
godot --headless --path game/godot --script res://check_scene.gd -- resource-recovery --checkpoint="$checkpoints/resource-recovery.json"
godot --headless --path game/godot --script res://check_scene.gd -- result-recovery --checkpoint="$checkpoints/result-recovery.json"
godot --headless --path game/godot --script res://check_scene.gd -- journal --checkpoint="$checkpoints/journal-campaign.json"
```

Сценарий `journal` использует кнопки и клавиатуру. Он проверяет отмену и
сохранение в диалоге, формат JSON, продолжение той же смены, отдельную
запись после подтверждённого сброса и экспорт из памяти при отказе диска.
В консоли выводятся SHA-256 трёх выгрузок, а сохранение кампании проверяется
по хэшу до и после экспорта. Для повтора откройте новый временный каталог:
сценарий сохраняет три выгрузки рядом с контрольными файлами кампании.

## Экспорт PCK и приложения macOS

После подготовки ресурсов и импорта экспортируйте PCK пресетом `macOS`.
PCK содержит игру и данные. Для запуска нужен отдельный бинарник Godot
4.7.2 Standard. Команда запуска переходит в каталог экспорта, чтобы
проект из исходников не участвовал в запуске. [Командная строка Godot][cli]

```sh
build_dir="$(mktemp -d)"
godot --headless --path game/godot --export-pack macOS "$build_dir/night-of-discoveries.pck"
(cd "$build_dir" && godot --main-pack "$build_dir/night-of-discoveries.pck")
```

Для отдельного приложения установите официальные шаблоны экспорта
Godot 4.7.2 Standard через `Editor → Manage Export Templates`. Затем
выполните из корня репозитория в том же сеансе терминала. Приложение
содержит свой движок и открывается из Finder или командой `open`.
[Экспорт на macOS][macos]

```sh
godot --headless --path game/godot --export-release macOS "$build_dir/Night of Discoveries.app"
codesign --verify --deep --strict --verbose=2 "$build_dir/Night of Discoveries.app"
open "$build_dir/Night of Discoveries.app"
```

Для ZIP используйте тот же пресет. Проверяйте подпись после распаковки.

```sh
godot --headless --path game/godot --export-release macOS "$build_dir/night-of-discoveries.zip"
ditto -x -k "$build_dir/night-of-discoveries.zip" "$build_dir/unpacked"
codesign --verify --deep --strict --verbose=2 "$build_dir/unpacked/Night of Discoveries.app"
```

Godot использует `application/config/name` в имени исполняемого файла и PCK.
Латинское имя `Night of Discoveries` позволяет штатно подписать пакет на
macOS. Название в окне и игре задано на русском, сохранения по-прежнему
лежат в каталоге `Science Day Godot Prototype`.

PCK занимает около 135 МиБ. Его запуск проверен с заблокированной сетью.
Приложение занимает около 300 МиБ. Локальный запуск и проверка целостности
ad-hoc подписи прошли на Apple M4. Для распространения через скачивание с
обычным открытием через Gatekeeper нужны подпись Developer ID и нотарификация.

Проверки кампании и карты прошли. Встроенный Godot Movie Maker записал
сценарии `mouse`, `keyboard` и `resource-recovery` при 1280 × 720,
1366 × 768, 1440 × 900 и 1920 × 1080. Выбранные исходные PNG-кадры
просмотрели напрямую. В просмотренных переходах не наблюдалось вспышек,
пустых кадров или показа прежнего результата как нового.

N08 остаётся открытым. Аудит не моделировал медленное чтение с локального
диска и окончательный вывод кадра композитором macOS. Браузерные проверки
`prefers-reduced-motion`, DOM и асинхронной загрузки по сети к Godot-порту
неприменимы.
[Критерии приёмки][design]

## Научные данные и права

Научный пакет содержит 15 снимков Hubble и 48 114 готовых результатов
для 22 архитектур. Игра выбирает результат по схеме сети и семи изменяемым
меткам вместо повторного обучения. В протоколе 9 обучающих, 3 проверочных
и 3 итоговых снимка. Итоговый набор был известен из предыдущих опытов.
[Таблица экспериментов][table] · [Протокол][protocol]

В атласе 2 058 звёзд, линии восьми созвездий, 24 архивные галактики и
19 историй открытий. У десяти историй есть точка на карте. Девять историй
без точных координат вынесены в раздел «Открытия по всему небу».
Генераторы сверяют SHA-256 исходных данных и сохраняют контрольные суммы,
сведения о происхождении и условия использования материалов в пакетах.

Архивные снимки ESA/Hubble и NASA из учебного набора используются по
CC BY 4.0 с кредитом каждого кадра. Иллюстрации Ники и обсерватории
созданы для Science Day с OpenAI image_gen и распространяются по
CC BY 4.0 в пределах прав участников проекта. Для материалов атласа
действуют условия, указанные в их источниках.
[Лицензии и атрибуция][notices] · [Происхождение иллюстраций][art]

[godot]: https://godotengine.org/download/archive/4.7.2-stable/
[cli]: https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html
[macos]: https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html
[design]: ../../docs/design-2026-10-09/night-of-discoveries.md#приёмка
[table]: ../../designlab/galaxy-shift/experiments/cnn-label-correction/cnn-experiments.json
[protocol]: ../../designlab/galaxy-shift/experiments/cnn-label-correction/protocol.json
[notices]: ../../THIRD_PARTY_NOTICES.md
[art]: ../../designlab/galaxy-shift/assets/art/ART-CREDITS.md
