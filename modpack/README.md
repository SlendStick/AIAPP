# Calradia Craft — сборка модов «Mount & Blade в Minecraft»

Основано на плане `mount_and_blade_to_minecraft.md`.

## Что внутри
- `mods.json` — список модов по группам (бой, конница, армия, осада, экономика и т.д.) и список того, что нужно написать с нуля.
- `../scripts/build_pack.py` — собирает `.mrpack` (формат Modrinth, открывается в Modrinth App / Prism / ATLauncher).

## Сборка
```bash
python3 scripts/build_pack.py   # создаст dist/calradia-craft.mrpack
```
Скрипт нужно запускать там, где есть доступ к `api.modrinth.com`. Если какой-то slug не найден — исправьте его в `mods.json` (slug смотрите в URL страницы мода на modrinth.com).

## Ручная установка
1. **Mount & Craft** (CurseForge, MC 1.21.1, Fabric) — не на Modrinth, ставится отдельно.
   Нужна установленная копия Mount & Blade: Warband для импорта Calradia.
2. Kingdom Come Combat (KCC) — зависимость Mount & Craft.
3. Проверьте версии загрузчика Fabric и MC на странице каждого мода.

## Что ещё предстоит написать (custom_mods_todo)
Стратегическая карта, дипломатия, турниры, пленники, кузница, выносливость/копьё/парирование, осадные орудия. Это отдельные Fabric-моды, в этом репозитории пока не начаты.
