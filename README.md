# 2026_1_team4 · Pulse

Проект команды по курсу «Разработка приложений на iOS» VK Group (2026)

## Описание

**Pulse** — музыкальный плеер для iOS.

- Список треков с обложками, исполнителем и длительностью
- Экран «Избранное»
- Плеер: play/pause, переключение треков, прогресс воспроизведения
- Треки хранятся локально в папке приложения (Application Support / TrackLibrary)

## Команда

| Участник | GitHub | Telegram |
|---|---|---|
| Матвей Авдеев | [@suhrobdomoiZ](https://github.com/suhrobdomoiZ) | [@suhrobdomoiZ](https://t.me/suhrobdomoiZ) |
| Даниил Суханов | [@DaniilSukhanov](https://github.com/DaniilSukhanov) | [@xDanchoPanchox](https://t.me/xDanchoPanchox) |
| Пётр Мареев | [@mapeevyou](https://github.com/mapeevyou) | [@mapeev](https://t.me/mapeev) |

## Распределение обязанностей

- **Матвей Авдеев** — TabBar
- **Пётр Мареев** — экран «Избранное»
- **Даниил Суханов** — сетевой слой, хранение информации, список треков

## Стек

- Swift, SwiftUI
- Архитектура MVVM: ViewModel + Protocol + Mock; модульная структура `App / Core / Features`
- Combine
- AVFoundation (обработка аудио в TrackLibraryService)
- Тесты: Swift Testing (юнит-тесты ViewModel)
- iOS 27+, без сторонних зависимостей

## Макеты / схемы

https://www.figma.com/design/9bu2skJ2QfQNmHGEZCQvqP/MusicPlayer

## Трекер задач

https://ru.yougile.com/team/654a3d402c6c/Project#IOS-5