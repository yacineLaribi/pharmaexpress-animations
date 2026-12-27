#!/usr/bin/env python3
"""Pre-render every state loop to a transparent animated WebP (Chrome + Pillow).

    python tools/render_webp.py [--fps 20] [--size 360] [--look glasses|binoculars|open-face] [state ...]
"""
import argparse, json, os, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ap = argparse.ArgumentParser()
ap.add_argument("states", nargs="*"); ap.add_argument("--fps", type=int, default=20); ap.add_argument("--size", type=int, default=360)
ap.add_argument("--look", choices=["glasses", "binoculars", "open-face"], default="glasses"); ap.add_argument("--chrome", default="google-chrome")
a = ap.parse_args()
COLS = 12


def render(state):
    with tempfile.TemporaryDirectory() as d:
        n, w, h = map(int, subprocess.check_output(["node", f"{ROOT}/tools/frames_sheet.js", state, str(a.fps), str(a.size), str(COLS), f"{d}/s.svg", a.look]).split())
        subprocess.run([a.chrome, "--headless=new", "--disable-gpu", "--no-first-run", "--hide-scrollbars", f"--user-data-dir={d}/profile", "--default-background-color=00000000",
                        f"--window-size={w},{h}", f"--screenshot={d}/s.png", f"file://{d}/s.svg"], check=True, timeout=90, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        sheet = Image.open(f"{d}/s.png").convert("RGBA")
        assert sheet.size == (w, h), (state, sheet.size, (w, h))
        z = a.size
        fr = [sheet.crop(((i % COLS) * z, i // COLS * z, (i % COLS + 1) * z, (i // COLS + 1) * z)) for i in range(n)]
        out = f"{ROOT}/03-prerendered-webp/{'' if a.look == 'glasses' else a.look + '/'}{state}.webp"
        fr[0].save(out, save_all=True, append_images=fr[1:], duration=round(1000 / a.fps), loop=0, quality=82, method=3)
        return f"{state}: {n} frames, {os.path.getsize(out) // 1024} KB"


os.makedirs(f"{ROOT}/03-prerendered-webp/{'' if a.look == 'glasses' else a.look}", exist_ok=True)
names = a.states or list(json.load(open(f"{ROOT}/rig/rig.json"))["states"])
with ThreadPoolExecutor(3) as ex:
    for r in ex.map(render, names): print(r)
