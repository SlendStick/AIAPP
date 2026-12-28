#!/usr/bin/env python3
"""Собирает .mrpack (формат Modrinth) из modpack/mods.json.

Запуск (на машине с доступом к api.modrinth.com):
    python3 scripts/build_pack.py [--out dist/calradia-craft.mrpack]

Для каждого slug запрашивает последнюю версию под нужный loader и MC,
берёт URL и хэши файла и пишет modrinth.index.json внутрь zip.
Тела модов в репозиторий не кладутся — только ссылки и хэши.
"""
import argparse
import json
import os
import sys
import urllib.parse
import urllib.request
import zipfile

API = "https://api.modrinth.com/v2"
UA = "calradia-craft-builder/0.1 (github.com/SlendStick/AIAPP)"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def get_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode("utf-8"))


def resolve(slug, mc, loader):
    q = urllib.parse.urlencode({
        "loaders": json.dumps([loader]),
        "game_versions": json.dumps([mc]),
    })
    versions = get_json(f"{API}/project/{slug}/version?{q}")
    if not versions:
        return None, f"нет версии {slug} для {loader} {mc}"
    v = versions[0]
    f = next((x for x in v["files"] if x.get("primary")), v["files"][0])
    entry = {
        "path": f"mods/{f['filename']}",
        "hashes": {"sha1": f["hashes"]["sha1"], "sha512": f["hashes"]["sha512"]},
        "env": {"client": "required", "server": "required"},
        "downloads": [f["url"]],
        "fileSize": f["size"],
    }
    return entry, None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="dist/calradia-craft.mrpack")
    args = ap.parse_args()

    with open(os.path.join(ROOT, "modpack", "mods.json"), encoding="utf-8") as fh:
        spec = json.load(fh)

    files, errors = [], []
    for group in spec["groups"].values():
        for mod in group:
            entry, err = resolve(mod["slug"], spec["minecraft"], spec["loader"])
            if err:
                errors.append(err)
            else:
                files.append(entry)
                print(f"ok  {mod['slug']}")

    if errors:
        print("\nОшибки:", *errors, sep="\n  ", file=sys.stderr)

    index = {
        "formatVersion": 1,
        "game": "minecraft",
        "versionId": "0.1.0",
        "name": spec["name"],
        "summary": "Копия Mount & Blade в Minecraft (моды + ручная установка Mount & Craft)",
        "files": files,
        "dependencies": {"minecraft": spec["minecraft"], "fabric-loader": "0.16.9"},
    }

    out = os.path.join(ROOT, args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("modrinth.index.json", json.dumps(index, ensure_ascii=False, indent=2))
    print(f"\nЗаписано: {out} ({len(files)} модов)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
