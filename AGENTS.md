# Study

Учебное приложение для iPhone, iPad и Mac. Исходное задание хранится в `Task.md.rtf`. План и критерии приёмки описаны в `ROADMAP.md`. Владелец согласовал реализацию этапа 1.

## Архитектура

- `App/` содержит один мультиплатформенный проект SwiftUI, общую схему `Study`, точки входа, навигацию и сборку зависимостей. Целевые версии для проверки — iOS/iPadOS 15 и macOS 11 с Xcode 16.4. Пакеты используют те же минимумы, если собираются для обеих платформ.
- `Packages/` содержит независимые локальные Swift Packages. Активный пакет получает `Package.swift`, `Sources/` и `Tests/` на этапе своей реализации. Приложение подключает готовые пакеты через локальные зависимости.
- Предметные модели и интерфейсы хранилища принадлежат Core. Управляемые объекты Core Data остаются внутри Core. Для тестов используются хранилище в памяти и временная SQLite-база. Приложение использует постоянное локальное хранилище. CloudKit запланирован на этап 10.
- Пакеты предметной логики не зависят от SwiftUI. DesignSystem не импортирует Core и предметные пакеты. App связывает интерфейс, хранилище и логирование. DevConsole может использовать интерфейс журнала из Core. Core не зависит от DevConsole.
- Ingest преобразует распознанный текст в черновики с привязкой к исходнику. ProblemEngine использует MathKit и общий контракт задач. Review владеет расписанием повторений. CyberCourse и Ielts используют общие контракты по мере необходимости, без зависимостей друг от друга.

## Кто чем владеет

| Зона | Ответственность |
| --- | --- |
| App, общий проект и схема | Ведущий разработчик. Точки входа, композиция пакетов, платформенная навигация, изменения `project.pbxproj` и слияние. |
| Core | Владелец данных. Модели, протоколы хранилищ, Core Data, инициализация и миграции. |
| Ingest | Владелец импорта. OCR, PDFKit, разметка, черновики, привязка к исходнику и тесты разметки. |
| ProblemEngine и MathKit | Владелец генератора. Шаблоны, вычисления, парсер, проверка ответов и воспроизводимость по seed. |
| Review | Владелец повторений. Расписание, состояния карточек и тесты переходов. |
| DevConsole | Владелец диагностики. Категории Logger, сохранение событий через Core, экспорт JSON и экран журнала. |
| DesignSystem и предметный интерфейс | Владелец UI. Токены, компоненты, адаптивность и доступность. Изменения App согласует ведущий. |
| CyberCourse и Ielts | Владельцы учебных модулей. Контент с источниками, учебные задания, форматы и подсчёт результатов. |
| Тесты шаблонов | Независимый ревьюер выводит эталон вторым алгоритмом и проверяет требования раздела 5.5 исходного задания. |

Это зоны ответственности, которые назначаются при начале этапа. Общие модели и протоколы согласуются у ведущего до параллельных изменений. При работе нескольких агентов у каждого своя ветка и worktree. На Mac одновременно работают не более трёх агентов. Слияние выполняет ведущий после сборки и тестов.

## Сборка и тесты

В полном Xcode откройте `App/Study.xcodeproj`, выберите схему `Study`, укажите `My Mac` или iPhone Simulator и нажмите ⌘R. Для проверки в терминале сначала определите UUID доступного симулятора.

```sh
xcode-select -p
xcodebuild -version
xcodebuild -showsdks
xcrun simctl list runtimes
xcrun simctl list devices available
xcodebuild -project App/Study.xcodeproj -scheme Study -showdestinations
```

```sh
xcodebuild -project App/Study.xcodeproj -scheme Study -destination 'platform=macOS' build
xcodebuild -project App/Study.xcodeproj -scheme Study -destination 'platform=macOS' test
xcodebuild -project App/Study.xcodeproj -scheme Study -destination 'generic/platform=iOS Simulator' build
xcodebuild -project App/Study.xcodeproj -scheme Study -destination 'platform=iOS Simulator,id=<UUID>' test
```

Команды из корня проекта для macOS с Command Line Tools 16.4 и Swift 6.1 или с полным Xcode:

```sh
swift build -Xswiftc -warnings-as-errors
swift test --disable-xctest
swift test --disable-xctest --package-path Packages/Core
swift test --disable-xctest --package-path Packages/DevConsole
swift test --disable-xctest --package-path Packages/DesignSystem
swift test --disable-xctest --package-path Packages/Ingest
swift test --disable-xctest --package-path Packages/MathKit
swift test --disable-xctest --package-path Packages/ProblemEngine
swift test --disable-xctest --package-path Packages/Review
swift test --disable-xctest --package-path Packages/CyberCourse
swift test --disable-xctest --package-path Packages/Ielts
swift run Study
```

Запуск из SwiftPM и приложение из Xcode на Mac используют разные каталоги данных: обычный Application Support для SwiftPM и контейнер App Sandbox для Xcode. Для проверки сохранения перезапускайте приложение тем же способом.

В текущей рабочей папке Git использует каталог `.study-git/`, поскольку среда запрещает запись в `.git/`. Пример команды из корня: `git --git-dir=.study-git --work-tree=. status`. Для команд с другим текущим каталогом использовать абсолютные пути.

## Правила работы

- Держать оболочку тонкой, выделять платформенные различия на границах и проверять доступность API по минимальным версиям. Обрабатывать ошибки явно и сохранять пользовательские данные при сбоях.
- Выполнять учебную логику детерминированно. Источник материала или параметры генерации хранятся вместе с результатом. Интеграция с ChatGPT ограничена копированием текста в буфер по действию пользователя.
- Добавлять в интерфейс только работающие функции. Работы следующих этапов записывать в ROADMAP. Учебный контент сопровождается источником, а заимствованный контент ещё и лицензией.
- Для каждой реализованной области проверять предусмотренные заданием инварианты. Каждый шаблон генератора проходит прогон минимум по 1000 seed и независимую проверку решений.
- Делать небольшие коммиты с понятными сообщениями. Удаление и перезапись пользовательских файлов требуют подтверждения. Завершать каждый этап сборкой без предупреждений, зелёными тестами и отчётом «что сделано / что проверить руками / известные ограничения».
