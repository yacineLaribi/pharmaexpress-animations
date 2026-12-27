#!/usr/bin/env python3
"""Stage 1: turn reference images into compact, flat-colour Bezier parts.

Every part is a list of layers [{fill, d}], bottom to top. Each tone mask also
contains the tones stacked above it, so neighbouring shapes overlap and never
show hairline gaps when the rig moves.

    python tools/trace_parts.py      ->  tools/build/traced.json
"""
import json, math, os
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import potrace
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FACE = f"{ROOT}/reference/gemini-poses/face.jpg"
HANDS = f"{ROOT}/reference/gemini-parts"
hx = lambda s: np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], float)


def trace(mask, scale, ox=0, oy=0, turd=60, alphamax=1.0, opt=0.9, nd=1):
    """Binary mask -> SVG path string using only M/C/L/Z in absolute coords."""
    out = []
    f = lambda p: f"{round(p.x / scale + ox, nd):g} {round(p.y / scale + oy, nd):g}"
    for c in potrace.Bitmap(Image.fromarray(~mask), blacklevel=0.5).trace(turdsize=turd, alphamax=alphamax, opticurve=True, opttolerance=opt):
        out.append("M" + f(c.start_point))
        for s in c.segments:
            out.append(f"L{f(s.c)}L{f(s.end_point)}" if s.is_corner else f"C{f(s.c1)} {f(s.c2)} {f(s.end_point)}")
        out.append("Z")
    return "".join(out)


def classify(img, names):
    pal = np.stack([hx(c) for c in names.values()])
    a = np.asarray(img, float)
    return np.argmin(((a[:, :, None, :] - pal) ** 2).sum(-1), axis=2)


def smooth(m, s):
    return ndi.gaussian_filter(m.astype(float), s) > 0.5


def biggest(m):
    lab, n = ndi.label(m)
    return m if n < 2 else lab == 1 + np.argmax(ndi.sum(m, lab, range(1, n + 1)))


def poly(shape, pts, k, ox, oy):
    im = Image.new("1", (shape[1], shape[0]))
    ImageDraw.Draw(im).polygon([((x - ox) * k, (y - oy) * k) for x, y in pts], fill=1)
    return np.array(im)


def face_crop(box, k):
    im = Image.open(FACE).convert("RGB").crop(box)
    return im.resize((im.width * k, im.height * k), Image.LANCZOS)


# ---------------------------------------------------------------- hands
SKIN = {"base": "#fdb788", "shade": "#ec9c71", "deep": "#d98256"}


def hand(name):
    im = Image.open(f"{HANDS}/{name}.jpg").convert("RGB")
    im = im.resize((im.width * 700 // max(im.size), im.height * 700 // max(im.size)), Image.LANCZOS)
    if name == "grip":
        im = im.transpose(Image.FLIP_LEFT_RIGHT)       # source is a screen-right hand; every sprite is screen-left
    k = classify(im, {**SKIN, "bg": "#0000ff"})
    sil = biggest(smooth(k != 3, 1.6))
    sh, dp = smooth((k == 1) | (k == 2), 1.3) & sil, smooth(k == 2, 1.1) & sil
    edge = ndi.binary_erosion(sil, iterations=3)       # drop the blue/skin fringe
    lab, n = ndi.label(sh)
    keep = [i for i in range(1, n + 1) if (sh & edge & (lab == i)).sum() > 0.45 * (lab == i).sum()]
    sh &= np.isin(lab, keep)
    return name, [{"fill": c, "d": trace(m, 1, turd=70)} for c, m in
                  ((SKIN["base"], sil), (SKIN["shade"], sh), (SKIN["deep"], dp & edge)) if m.any()]


# ---------------------------------------------------------------- hair
def hair(_):
    k, box = 2, (240, 0, 780, 500)
    im = face_crop(box, k)
    names = {"base": "#ece7f4", "shade": "#d1cae0", "deep": "#b9b0c5", "bg": "#ffffff", "skin": "#fdb788",
             "skin2": "#ec9c71", "dark": "#3d3739", "green": "#127f5f", "green2": "#0e5245"}
    c = classify(im, names)
    m = smooth(c <= 2, 1.5)
    face = poly(m.shape, [(398, 240), (420, 200), (500, 165), (595, 165), (630, 220), (640, 330), (632, 390),
                          (590, 460), (520, 515), (455, 465), (405, 390)], k, box[0], box[1])
    eyes = poly(m.shape, [(415, 285), (620, 285), (625, 480), (415, 480)], k, box[0], box[1])
    coat = poly(m.shape, [(425, 497), (600, 497), (600, 500), (425, 500)], k, box[0], box[1]) | poly(m.shape, [(418, 466), (470, 440), (580, 440), (612, 466), (612, 500), (418, 500)], k, box[0], box[1])
    lab, n = ndi.label(m & ~eyes & ~coat)      # keep the loose tufts behind the ears
    m = np.isin(lab, [i for i, a in enumerate(ndi.sum(m, lab, range(1, n + 1)), 1) if a > 500])
    shade, deep = smooth((c == 1) | (c == 2), 1.3) & m, smooth(c == 2, 1.3) & m
    deep = deep | (face & poly(m.shape, [(380, 262), (660, 262), (660, 470), (380, 470)], k, box[0], box[1]))                              # reads as shadow if a sliver shows beside the cheek
    for e in ([(387, 258), (412, 258), (412, 345), (387, 345)], [(626, 258), (646, 258), (646, 345), (626, 345)]):
        deep |= poly(m.shape, e, k, box[0], box[1])      # shadow where the hairline meets the temples
    inner = ndi.binary_erosion(m, iterations=3)
    lab, n = ndi.label(shade)
    good = [i for i, (a, b) in enumerate(zip(ndi.sum(shade & inner, lab, range(1, n + 1)), ndi.sum(shade, lab, range(1, n + 1))), 1) if a > .5 * b]
    shade &= np.isin(lab, good)
    im2 = Image.new('1', (m.shape[1], m.shape[0])); dr = ImageDraw.Draw(im2)
    for cx in (383, 650):                          # hair continues behind the ears, seen when the head turns
        dr.ellipse([(cx - 23 - box[0]) * k, (352 - 42 - box[1]) * k, (cx + 23 - box[0]) * k, (352 + 42 - box[1]) * k], fill=1)
    full = ndi.binary_fill_holes(m | face) | np.array(im2)
    for e in ([(352, 296), (408, 296), (408, 408), (352, 408)], [(628, 296), (680, 296), (680, 408), (628, 408)]):
        shade |= poly(m.shape, e, k, box[0], box[1]) & full      # hair seen behind the ears when the head turns
    front = poly(m.shape, [(404, 306), (396, 262), (384, 235), (430, 130), (500, 95), (595, 95), (645, 150), (664, 235), (655, 300), (640, 300), (632, 262)], k, box[0], box[1])
    t = lambda x, **o: trace(x, k, box[0], box[1], turd=90, **o)
    col = [names["base"], names["shade"], names["deep"]]
    return "hair", {"back": [{"fill": f, "d": t(x)} for f, x in zip(col, (full, shade, deep))],
                    "front": [{"fill": f, "d": t(x & front)} for f, x in zip(col, (m, shade, deep & m))]}


# ---------------------------------------------------------------- skin, ears, beard, nose
def face(_):
    k, box = 3, (340, 150, 700, 530)
    im = face_crop(box, k)
    c = classify(im, {"base": "#fdb788", "shade": "#ec9c71", "dark": "#3d3739", "hair": "#ece7f4", "hair2": "#d1cae0",
                      "hair3": "#b9b0c5", "bg": "#ffffff", "lip": "#ab7255", "line": "#cd7851"})
    reg = lambda pts: poly(c.shape, pts, k, box[0], box[1])
    t = lambda x, turd=80: trace(x, k, box[0], box[1], turd=turd)
    skin, shade, dark = c <= 1, smooth((c == 1) | (c == 8), 1.6), smooth(c == 2, 1.6)
    earL, earR = reg([(350, 300), (404, 300), (404, 402), (350, 402)]), reg([(632, 300), (690, 300), (690, 402), (629, 402)])
    ear = lambda r: [{"fill": "#fdb788", "d": t(biggest(smooth((skin | (c == 8)) & r, 2)))},
                     {"fill": "#ec9c71", "d": t(biggest(shade & r))}]
    beard = biggest(dark & reg([(390, 335), (425, 335), (455, 455), (585, 455), (612, 335), (645, 335), (640, 470), (520, 530), (400, 470)]))
    return "face", {"earL": ear(earL), "earR": ear(earR),
                    "beard": [{"fill": "#393334", "d": t(beard)}],
                    "nose": [{"fill": "#e8976c", "d": t(shade & reg([(480, 300), (512, 300), (545, 372), (545, 395), (480, 395)]))}],
                    "chin": [{"fill": "#c98360", "d": t(smooth((c == 7) | (c == 8), 1.5) & reg([(490, 435), (550, 435), (550, 460), (490, 460)]), 20)}],
                    "brow_shade": [{"fill": "#f0a277", "d": t(shade & reg([(400, 160), (640, 160), (640, 262), (590, 250), (480, 250), (400, 300)]))}]}


# ---------------------------------------------------------------- scrubs, neck, cape collar
def torso(_):
    k, box = 2, (230, 480, 810, 1024)
    im = face_crop(box, k)
    names = {"g": "#0a6651", "gd": "#0a584a", "gs": "#075144", "co": "#148162", "cd": "#0e5245", "coat": "#f1effa",
             "w": "#ffffff", "cs": "#d8daf1", "cf": "#bec2db", "skin": "#fdb788", "sk2": "#ec9c71", "dark": "#3d3739"}
    c = classify(im, names)
    reg = lambda pts: poly(c.shape, pts, k, box[0], box[1])
    t = lambda x, turd=90: trace(x, k, box[0], box[1], turd=turd)
    green = smooth(c <= 4, 1.6)
    mid = reg([(425, 515), (470, 515), (590, 515), (612, 540), (622, 760), (666, 1010), (384, 1010), (430, 800)])
    scr = green & mid
    colL, colR = reg([(235, 500), (438, 500), (438, 530), (385, 572), (235, 600)]), reg([(606, 500), (800, 500), (800, 600), (690, 592), (606, 520)])
    col = lambda r: [{"fill": "#148162", "d": t(green & r)}, {"fill": "#0b6e56", "d": t(smooth((c <= 2) | (c == 4), 1.6) & r)},
                     {"fill": "#0a4f42", "d": t(smooth((c == 4) | (c == 2), 1.6) & r)}]
    fold = smooth((c == 7) | (c == 8), 1.6)
    return "torso", {"scrubs": [{"fill": "#0a6651", "d": t(scr)}, {"fill": "#08594a", "d": t(smooth((c == 1) | (c == 2) | (c == 4), 1.6) & mid)}],
                     "collarL": col(colL), "collarR": col(colR),
                     "folds": [{"fill": "#d8daf1", "d": t(fold & reg([(335, 590), (425, 590), (425, 920), (370, 920), (335, 680)]))},
                               {"fill": "#d8daf1", "d": t(fold & reg([(618, 590), (712, 590), (712, 690), (650, 920), (618, 920)]))}]}


def question(_):
    """The '?' from the official `super decu.svg` artwork."""
    im = Image.open(f"{ROOT}/reference/official/question.png").convert("RGB")
    im = im.resize((im.width * 4, im.height * 4), Image.LANCZOS)
    a = np.asarray(im, float)
    m = smooth((a[:, :, 0] < 110), 3)
    return "question", [{"fill": "#0a6f58", "d": trace(m, 4, -70, -90, turd=400)}]


def run(j):
    return globals()[j[0]](j[1])


if __name__ == "__main__":
    jobs = [("hand", h) for h in ("palm", "grip", "pinch", "wipe", "fist", "bino")] + [("hair", 0), ("face", 0), ("torso", 0), ("question", 0)]
    out = {"hands": {}}
    with ProcessPoolExecutor(max_workers=max(1, (os.cpu_count() or 4) // 2)) as ex:
        for (kind, _), (name, val) in zip(jobs, ex.map(run, jobs)):
            (out["hands"] if kind == "hand" else out)[name] = val
    json.dump(out, open(f"{ROOT}/tools/build/traced.json", "w"), indent=0)
    print("bytes", len(json.dumps(out)), {n: [len(l["d"]) for l in v] for n, v in out["hands"].items()})
    print({p: {n: [len(l["d"]) for l in v] for n, v in out[p].items()} for p in ("hair", "face", "torso")})
