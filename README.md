# Луна

Приложение для iPhone: трекер цикла с прогнозом, календарём и дневником самочувствия. SwiftUI, iOS 17, без сторонних пакетов.

<img src="Luna/Assets.xcassets/AppIcon.appiconset/icon.png" width="128" alt="Иконка">

## Что умеет
- Прогноз цикла, фертильных дней и симптомов по записям.
- Дневник: самочувствие, настроение, температура, тесты.
- Статистика и отчёт в PDF.
- Импорт истории из Flo.
- 3D-луна на главном экране (SceneKit, текстуры NASA LRO).
- Доступ для партнёра по коду: данные шифруются на телефоне, сервер хранит только шифр.
- ИИ-ассистент через свой сервер.
- Вход по Face ID.

## Сборка
Нужен Xcode и [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
xcodegen generate
open Luna.xcodeproj
```

Без платформы iOS в Xcode файл `.ipa` без подписи собирает `scripts/build-ipa.sh`, тесты запускает `scripts/test.sh`.

## Сервер
Нужен только для партнёра и ассистента, остальное работает без него. `server/cyclesync.py` написан на чистом Python и хранит данные в SQLite.

1. Задать `DEEPSEEK_API_KEY` и `LUNA_APP_TOKEN` в `/etc/cyclesync.env`.
2. Вписать свой адрес вместо `luna.example.com` в `Luna/Sync/SyncClient.swift`.
3. Вписать тот же токен вместо `CHANGE_ME` в `Luna/Sync/AssistantClient.swift`.

Проверка сервера: `python3 server/cyclesync.py --test`.

## Важно
Прогнозы приблизительные. Приложение не ставит диагнозы и не годится как средство контрацепции.
