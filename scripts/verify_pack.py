#!/usr/bin/env python3
"""Проверка сборки модпака без запуска Minecraft.

Проверяет:
  1. modpack/mods.json: обязательные поля, дубли slug, пустые группы.
  2. Если передан .mrpack: структура zip, modrinth.index.json, поля файлов,
     длина sha1/sha512, схема путей mods/*.jar, уникальность путей.
  3. --online: каждый slug существует на Modrinth и есть версия для
     нужного loader и MC (нужен доступ к api.modrinth.com).

Запуск:
    python3 scripts/verify_pack.py                      # только спецификация
    python3 scripts/verify_pack.py dist/calradia-craft.mrpack
    python3 scripts/verify_pack.py --online
"""
import argparse
import json
import os
import re
import sys
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")


def check_spec(path):
    errs = []
    with open(path, encoding="utf-8") as fh:
        spec = json.load(fh)
    for key in ("name", "minecraft", "loader", "groups"):
        if key not in spec:
            errs.append(f"mods.json: нет поля {key!r}")
    if spec.get("loader") not in ("fabric", "forge", "neoforge", "quilt"):
        errs.append(f"mods.json: неизвестный loader {spec.get('loader')!r}")
    seen = {}
    for gname, mods in spec.get("groups", {}).items():
        if not mods:
            errs.append(f"группа {gname} пустая")
        for m in mods:
            slug = m.get("slug", "")
            if not SLUG_RE.match(slug):
                errs.append(f"некорректный slug {slug!r} в группе {gname}")
            if slug in seen:
                errs.append(f"дубль slug {slug!r} ({seen[slug]} и {gname})")
            seen[slug] = gname
            if not m.get("why"):
                errs.append(f"у {slug} нет описания 'why'")
    return spec, seen, errs


def check_mrpack(path):
    errs = []
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        if "modrinth.index.json" not in names:
            return [f"в {path} нет modrinth.index.json"]
        idx = json.loads(z.read("modrinth.index.json"))
    if idx.get("formatVersion") != 1 or idx.get("game") != "minecraft":
        errs.append("неверные formatVersion/game в индексе")
    if "minecraft" not in idx.get("dependencies", {}):
        errs.append("нет зависимости minecraft")
    paths = set()
    for f in idx.get("files", []):
        p = f.get("path", "")
        if not re.match(r"^mods/[^/]+\.jar$", p):
            errs.append(f"странный путь файла {p!r}")
        if p in paths:
            errs.append(f"дубль файла {p!r}")
        paths.add(p)
        h = f.get("hashes", {})
        if len(h.get("sha1", "")) != 40 or len(h.get("sha512", "")) != 128:
            errs.append(f"неверные хэши у {p}")
        if not f.get("downloads", [""])[0].startswith("https://"):
            errs.append(f"ссылка не https у {p}")
    return errs


def check_online(spec):
    errs = []
    ua = {"User-Agent": "calradia-craft-verify/0.1 (github.com/SlendStick/AIAPP)"}
    for group in spec["groups"].values():
        for m in group:
            url = (f"https://api.modrinth.com/v2/project/{m['slug']}/version?"
                   f"loaders=%5B%22{spec['loader']}%22%5D&game_versions=%5B%22{spec['minecraft']}%22%5D")
            try:
                with urllib.request.urlopen(urllib.request.Request(url, headers=ua), timeout=30) as r:
                    versions = json.loads(r.read())
                if not versions:
                    errs.append(f"{m['slug']}: нет версии для {spec['loader']} {spec['minecraft']}")
                else:
                    print(f"ok  {m['slug']}")
            except Exception as e:  # сеть или 404
                errs.append(f"{m['slug']}: {e}")
    return errs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mrpack", nargs="?")
    ap.add_argument("--online", action="store_true")
    args = ap.parse_args()

    spec_path = os.path.join(ROOT, "modpack", "mods.json")
    spec, seen, errs = check_spec(spec_path)
    print(f"спецификация: {len(seen)} модов в {len(spec['groups'])} группах")
    if args.mrpack:
        errs += check_mrpack(args.mrpack)
    if args.online:
        errs += check_online(spec)
    for e in errs:
        print("ОШИБКА:", e)
    print("ИТОГ:", "OK" if not errs else f"{len(errs)} ошибок")
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main())
