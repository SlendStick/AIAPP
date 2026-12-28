# Calradia Strategy

Свой мод: стратегическая карта Calradia (первый из семи модов из `modpack/mods.json` → `custom_mods_todo`).

## Статус
- `StrategicMap.java` — модель без зависимостей от Minecraft: поселения, дороги, лорды, движение по дням. Логика рассчитана на обычные юнит-тесты.
- `CalradiaStrategy.java` — точка входа Fabric (только лог).
- **Не собрано и не запускалось**: в песочнице нет javac, Gradle и доступа к Maven/Mojang, поэтому код не компилировался.

## Сборка (на своей машине, JDK 21)
```bash
cd mods/calradia-strategy
./gradlew build      # нужен gradle wrapper: gradle wrapper --gradle-version 8.10
```
Результат: `build/libs/calradia-strategy-0.1.0.jar`.
