#!/usr/bin/env python3
"""Tune Godot texture .import files for the Living Dungeon look test.

Run after the first `godot --import`, then run `godot --import` again:

  - world PBR textures (all *.jpg in textures/): VRAM compressed + mipmaps,
    *_nor_gl.jpg normal maps flagged as normal maps
  - blood splat / contact shadow: lossless + mipmaps (they need clean alpha)
  - model textures extracted from the GLBs (`<model>_0.jpg` base colour,
    `_1.jpg` metal/rough/occlusion, `_2.jpg` normal map): VRAM compressed +
    mipmaps; `_2.jpg` is flagged as a normal map

The files are committed, so a fresh clone gets the same settings on first import.
"""
import glob
import os
import re

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "assets")


def set_param(text: str, key: str, value: str) -> str:
    pattern = re.compile(r"^" + re.escape(key) + r"=.*$", re.M)
    if pattern.search(text):
        return pattern.sub(lambda _m: f"{key}={value}", text)
    return text.replace("[params]", f"[params]\n{key}={value}", 1)


def tune(pattern: str, *, vram: bool, mipmaps: bool, normal_map: bool = False) -> int:
    count = 0
    for path in sorted(glob.glob(os.path.join(BASE, pattern))):
        with open(path, "r", encoding="utf-8") as fh:
            text = fh.read()
        if vram:
            text = set_param(text, "compress/mode", "2")
            text = set_param(text, "detect_3d/compress_to", "0")
        if mipmaps:
            text = set_param(text, "mipmaps/generate", "true")
        if normal_map:
            text = set_param(text, "compress/normal_map", "1")
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
        count += 1
    return count


def main() -> None:
    pbr_files = [
        p for p in glob.glob(os.path.join(BASE, "textures", "*.jpg.import"))
    ]
    n = 0
    for path in sorted(pbr_files):
        is_normal = "_nor_gl" in os.path.basename(path)
        with open(path, "r", encoding="utf-8") as fh:
            text = fh.read()
        text = set_param(text, "compress/mode", "2")
        text = set_param(text, "detect_3d/compress_to", "0")
        text = set_param(text, "mipmaps/generate", "true")
        if is_normal:
            text = set_param(text, "compress/normal_map", "1")
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
        n += 1
    n += tune(os.path.join("textures", "*.png.import"), vram=False, mipmaps=True)
    n += tune(os.path.join("models", "*_[0-9].jpg.import"), vram=True, mipmaps=True)
    # third embedded texture of every ported model = tangent space normal map
    for path in sorted(glob.glob(os.path.join(BASE, "models", "*_2.jpg.import"))):
        with open(path, "r", encoding="utf-8") as fh:
            text = fh.read()
        text = set_param(text, "compress/normal_map", "1")
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
    print(f"tuned {n} .import files")


if __name__ == "__main__":
    main()
