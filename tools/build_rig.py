#!/usr/bin/env python3
"""Stage 2: assemble rig/rig.json from traced parts + hand-authored parts, poses and choreography.

This file is the single source of truth for how the mascot LOOKS and MOVES.
The JS and Dart engines only know how to evaluate it.

    python tools/build_rig.py
"""
import json, os, re
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = json.load(open(f"{ROOT}/tools/build/traced.json"))
L = lambda fill, d: {"fill": fill, "d": d}


# ------------------------------------------------------------------ path helpers
def circ(cx, cy, rx, ry=None):
    ry = ry or rx
    a, b = rx * .5523, ry * .5523
    return (f"M{cx - rx:g} {cy:g}C{cx - rx:g} {cy - b:g} {cx - a:g} {cy - ry:g} {cx:g} {cy - ry:g}C{cx + a:g} {cy - ry:g} {cx + rx:g} {cy - b:g} {cx + rx:g} {cy:g}"
            f"C{cx + rx:g} {cy + b:g} {cx + a:g} {cy + ry:g} {cx:g} {cy + ry:g}C{cx - a:g} {cy + ry:g} {cx - rx:g} {cy + b:g} {cx - rx:g} {cy:g}Z")


def ring(r0, r1):
    a, b, k, j = r0, r1, r0 * .5523, r1 * .5523
    return circ(0, 0, a) + (f"M{-b:g} 0C{-b:g} {j:g} {-j:g} {b:g} 0 {b:g}C{j:g} {b:g} {b:g} {j:g} {b:g} 0C{b:g} {-j:g} {j:g} {-b:g} 0 {-b:g}C{-j:g} {-b:g} {-b:g} {-j:g} {-b:g} 0Z")


def rrect(x, y, w, h, r):
    k = r * .4477
    X, Y = x + w, y + h
    return (f"M{x + r:g} {y:g}L{X - r:g} {y:g}C{X - k:g} {y:g} {X:g} {y + k:g} {X:g} {y + r:g}L{X:g} {Y - r:g}C{X:g} {Y - k:g} {X - k:g} {Y:g} {X - r:g} {Y:g}"
            f"L{x + r:g} {Y:g}C{x + k:g} {Y:g} {x:g} {Y - k:g} {x:g} {Y - r:g}L{x:g} {y + r:g}C{x:g} {y + k:g} {x + k:g} {y:g} {x + r:g} {y:g}Z")


def cross(cx, cy, half, thick, r):
    return rrect(cx - half, cy - thick / 2, 2 * half, thick, r) + rrect(cx - thick / 2, cy - half, thick, 2 * half, r)


def absolutise(d):
    """Official Illustrator paths (relative, H/V/S shorthand) -> absolute M/L/C/Z."""
    tok = re.findall(r"[MmLlHhVvCcSsZz]|-?(?:\d+\.\d*|\.\d+|\d+)(?:e-?\d+)?", d)
    out, i, x, y, sx, sy, pc, cmd = [], 0, 0., 0., 0., 0., None, None
    n = lambda: float(tok[i])
    while i < len(tok):
        if tok[i].isalpha():
            cmd = tok[i]; i += 1
            if cmd in "Zz":
                out.append("Z"); x, y, pc = sx, sy, None
                continue
        r, c = cmd.islower(), cmd.upper()
        cnt = {"M": 2, "L": 2, "H": 1, "V": 1, "C": 6, "S": 4}[c]
        v = [float(t) for t in tok[i:i + cnt]]; i += cnt
        ox, oy = (x, y) if r else (0, 0)
        if c == "H": x = v[0] + ox; pts = [(x, y)]; c = "L"
        elif c == "V": y = v[0] + oy; pts = [(x, y)]; c = "L"
        else: pts = [(v[j] + ox, v[j + 1] + oy) for j in range(0, cnt, 2)]
        if c == "S": pts = [(2 * x - pc[0], 2 * y - pc[1]) if pc else (x, y)] + pts; c = "C"
        x, y = pts[-1]
        pc = pts[1] if c == "C" else None
        if c == "M": sx, sy = x, y; cmd = "l" if r else "L"
        out.append(c + " ".join(f"{a:.2f} {b:.2f}" for a, b in pts))
    return "".join(out)


def official(name):
    root = ET.parse(f"{ROOT}/{name}").getroot(); N = "{http://www.w3.org/2000/svg}"
    st = dict(re.findall(r"\.(cls-\d+)\s*\{\s*fill:\s*([^;]+);", root.find(f".//{N}style").text))
    return root, N, st


def logo():
    root, N, st = official("super.svg")
    out = []
    for g in root.iter(N + "g"):
        ps = [c for c in g if c.tag == N + "path"]
        if 0 < len(ps) < 10:
            out += [L(st.get(p.get("class"), "none"), absolutise(p.get("d"))) for p in ps]
    return [o for o in out if o["fill"].startswith("#")]


# ------------------------------------------------------------------ parts
LOGO_LENS = ("M-40 2L-61 2C-71 2 -79 10 -79 21C-79 32 -71 40 -61 40L-41 40L-41 54C-41 65 -33 73 -22 73C-11 73 -2 65 -2 54L-2 40C21 39 40 22 40 0"
             "C40 -22 22 -40 0 -40C-22 -40 -40 -22 -40 2Z")
parts = {
    "hairBack": T["hair"]["back"], "hairFront": T["hair"]["front"],
    "earL": T["face"]["earL"], "earR": T["face"]["earR"],
    "beard": T["face"]["beard"], "nose": T["face"]["nose"], "chin": T["face"]["chin"], "browShade": T["face"]["brow_shade"],
    "skin": [L("#fdb788", "M402 262C400 200 440 142 500 136L595 136C626 152 638 200 638 262C641 310 638 345 631 385C618 425 595 460 560 488C535 507 505 507 480 488C443 460 418 425 407 385C399 345 400 310 402 262Z")],
    "neck": [L("#fdb788", "M458 430L584 430L586 530C590 548 602 560 600 562L524 702L442 562C450 556 456 548 458 530Z"),
             L("#f09d70", "M459 470L585 470L585 512C566 548 540 560 512 556C484 550 466 532 459 512Z")],
    "coat": [L("#f3f1fa", "M458 498C440 506 430 520 416 536L374 578C340 556 282 562 250 592C222 640 230 700 268 730C296 790 296 880 292 940C288 1040 276 1200 252 1338C300 1364 380 1372 446 1356L396 1120L652 1120L602 1356C668 1372 748 1364 796 1338C772 1200 760 1040 756 940C752 880 752 790 780 730C818 700 826 640 798 592C766 562 708 556 674 578L632 536C618 520 604 506 590 498L588 530L524 700L440 560Z"),
             L("#dcdef2", "M282 742C300 800 298 880 294 940C290 1040 278 1200 252 1338C268 1348 284 1354 300 1358C312 1180 316 1000 312 900C308 830 300 780 282 742Z"),
             L("#dcdef2", "M766 742C748 800 750 880 754 940C758 1040 770 1200 796 1338C780 1348 764 1354 748 1358C736 1180 732 1000 736 900C740 830 748 780 766 742Z"),
             L("#ffffff", "M590 498C604 506 618 520 632 536L688 592L640 632L704 660C690 740 660 810 640 880C628 830 606 790 607 740L611 600C606 560 598 540 588 526Z")],
    "coatFold": T["torso"]["folds"],
    "button": [L("#bcc0d9", circ(382, 941, 13, 14))],
    "trousers": [L("#075144", "M376 1080L672 1080C684 1190 650 1268 524 1274C398 1268 364 1190 376 1080Z")],
    "scrubs": T["torso"]["scrubs"],
    "scrubsLow": [L("#0a6651", "M393.5 1004L647 1004C662 1060 668 1110 664 1160C580 1176 470 1176 384 1160C378 1110 380 1060 393.5 1004Z"),
                  L("#08594a", "M393.5 1004L438 1004C424 1056 404 1106 390 1150L382 1150C380 1100 382 1050 393.5 1004Z"), L("#08594a", "M620 1004L647 1004C656 1040 662 1080 663 1112C654 1070 640 1034 620 1004Z"),
                  L("#08594a", "M384 1146C470 1162 580 1162 664 1146L664 1166C580 1182 470 1182 384 1166Z")],
    "collarL": T["torso"]["collarL"], "collarR": T["torso"]["collarR"],
    "logo": logo(), "question": T["question"],
    # -------- props. Each is drawn around its own origin.
    "bino": [L("#024b3d", "M-20 -46L42 -46L42 34L-20 34Z"), L("#0c5f4e", "M-20 -46L42 -46L42 -32L-20 -32Z"),
             L("#0b7059", circ(-68, -31, 42) + circ(-68, 31, 42) + circ(-99, 0, 42) + circ(-37, 0, 42) + rrect(-99, -31, 62, 62, 4)),
             L("#5eeeb1", cross(-68, 0, 56, 47, 15)), L("#7ff8c4", rrect(-124, -23.5, 44, 47, 15) + rrect(-91.5, -56, 18, 112, 9)), L("#4ae5a4", rrect(-56, -23.5, 44, 47, 15)),
             L("#0b7059", circ(80, 0, 61)), L("#5eeeb1", circ(80, 0, 46)), L("#168c6b", circ(80, 0, 38))],
    "binoIris": [L("#0f7a5e", circ(83, 2, 26))],
    "binoDim": [L("#0a4f42", cross(-68, 0, 56, 47, 15)), L("#0a4f42", circ(80, 0, 46))],          # lenses going dark: blink, power cut
    "strap": [L("#024b3d", "M-134 -15L134 -15L134 11L-134 11Z")],                                   # only peeks out at the temple when he turns
    "bigLens": [L("#0b7059", circ(0, 0, 78)), L("#5eeeb1", circ(0, 0, 62)), L("#168c6b", circ(0, 0, 51))],
    "bigIris": [L("#0f7a5e", circ(0, 0, 35)), L("#d5fbea", circ(-17, -24, 16, 10)), L("#7fe0bb", circ(17, 27, 12, 6))],
    "glint": [L("#d5fbea", circ(66, -20, 13, 8)), L("#d5fbea", rrect(-86, -48, 10, 22, 5)), L("#7fe0bb", circ(94, 22, 11, 5))],
    "loupeRim": [L("#065a48", ring(90, 73)), L("#0b7059", ring(90, 79))],
    "loupeHandle": [L("#0b7059", "M-11 84L11 84L12 122L-12 122Z"), L("#065a48", rrect(-15, 112, 30, 128, 14)), L("#0b7059", rrect(-15, 112, 13, 128, 6))],
    "loupeGlass": [L("#f7c79c", circ(0, 0, 77))],
    "loupeShine": [L("#ffffff", "M-52 -34C-40 -56 -18 -66 4 -64C10 -63 10 -55 3 -54C-16 -53 -32 -44 -42 -28C-46 -22 -55 -27 -52 -34Z"), L("#ffffff", circ(26, -54, 7))],
    "sheet": [L("#c3c8e3", "M-72 -178L76 -178L76 24L-66 24Z"), L("#f7f7fe", "M-68 -174L68 -174L68 16L-68 16Z"), L("#0b7059", cross(-38, -140, 19, 13, 3)),
              L("#4de686", rrect(-6, -154, 58, 7, 3.5) + rrect(-6, -136, 38, 7, 3.5) + rrect(-52, -100, 104, 7, 3.5) + rrect(-52, -80, 88, 7, 3.5) + rrect(-52, -60, 98, 7, 3.5) + rrect(4, -18, 46, 7, 3.5))],
    "plug": [L("#c9fbe6", rrect(26, -20, 34, 9, 4) + rrect(26, 12, 34, 9, 4)), L("#36c991", "M-36 -14C-20 -26 0 -28 14 -28L14 28C0 28 -20 26 -36 14Z"), L("#5eeeb1", rrect(12, -34, 16, 68, 6))],
    "socket": [L("#36c991", "M-36 -14C-20 -26 0 -30 14 -30L14 30C0 30 -20 26 -36 14Z"), L("#5eeeb1", rrect(8, -36, 22, 72, 9)), L("#024b3d", rrect(22, -20, 8, 11, 3) + rrect(22, 9, 8, 11, 3))],
    "drop": [L("#5eeeb1", "M0 -34C12 -14 20 -2 20 11C20 23 11 31 0 31C-11 31 -20 23 -20 11C-20 -2 -12 -14 0 -34Z"), L("#c9fbe6", "M-11 8C-11 0 -7 -6 -4 -9C-1 -11 0 -8 -2 -4C-4 0 -5 5 -4 11C-4 17 -11 16 -11 8Z")],
    "tick": [L("#36c991", "M-34 28C-44 26 -47 18 -44 10L-26 -34C-24 -40 -18 -42 -12 -39L4 -31C9 -28 10 -22 7 -17L-22 23C-25 27 -29 29 -34 28Z"),
             L("#36c991", "M-6 62C-16 62 -19 52 -12 46L30 10C35 6 41 7 45 12L55 26C58 32 56 38 50 40Z")],
    "box": [L("#b4bad9", "M-74 -170L-48 -184L86 -184L86 8L60 22L-74 22Z"), L("#cfd3ec", "M58 -168L82 -180L82 6L58 18Z"), L("#e4e6f8", "M-70 -168L-46 -180L82 -180L58 -168Z"), L("#fbfbff", "M-70 -168L58 -168L58 18L-70 18Z"), L("#0b7059", "M-70 -34L58 -34L58 18L-70 18Z"), L("#075144", "M58 -34L82 -46L82 6L58 18Z"),
            L("#4de686", cross(-6, -101, 40, 27, 6)), L("#5eeeb1", rrect(-56, -18, 62, 8, 4) + rrect(-56, 0, 40, 8, 4))],
    # Crocs with a logo charm (character bible, page 4)
    "shoe": [L("#ec9c71", "M-24 -74L24 -74L28 -14L-30 -14Z"), L("#fdb788", "M-10 -74L24 -74L28 -14L-6 -14Z"),
             L("#054539", "M-46 20C-50 30 -48 42 -42 46L110 46C120 42 122 30 116 20Z"),
             L("#0f7d5e", "M-44 -14C-50 0 -50 18 -46 28L117 28C118 6 102 -12 78 -22C58 -31 44 -44 26 -46C16 -46 12 -34 6 -22C-6 -12 -28 -20 -44 -14Z"),
             L("#17956f", "M26 -46C44 -44 58 -31 78 -22C94 -15 106 -6 112 6C86 -8 52 -14 20 -34C22 -41 23 -45 26 -46Z"),
             L("#0b6650", "M-50 -16C-30 -30 -6 -26 14 -24L12 -10C-8 -12 -30 -14 -46 0Z"), L("#c3c8e3", circ(10, -17, 7)),
             L("#054539", circ(98, 14, 4.5) + circ(82, 18, 4.5) + circ(30, 14, 4.5) + circ(38, -26, 4)),
             L("#072d2e", rrect(46, -16, 30, 30, 7)), L("#4de686", circ(64, -5, 7.5) + rrect(50, 0, 14, 7, 3.5) + rrect(57, 0, 7, 12, 3.5))],
    # The glasses: logo-shaped lens over his right eye, small round lens over the left, translucent mint acetate (bible, page 5).
    # Origin: centre of the logo lens' circle.
    "glassTint": [dict(L("#4de686", LOGO_LENS), o=.68), dict(L("#4de686", circ(131, 9, 32)), o=.6)],
    "glassFrame": [dict(L("#ffffff", "M-40 2L-19 2C-9 2 -2 9 -2 19L-2 40L-40 40Z"), o=.86),
                   dict(stroke="#12965a", w=6.5, d="M40 3C54 -9 84 -11 99 5"), dict(stroke="#12965a", w=6.5, d="M163 8L190 6"),
                   dict(stroke="#12965a", w=6, d=LOGO_LENS), dict(stroke="#12965a", w=6, d=circ(131, 9, 32))],
    "glassShine": [dict(L("#ffffff", "M4 -29C17 -27 27 -17 29 -4C30 2 24 3 22 -3C19 -13 12 -20 3 -22C-3 -23 -2 -30 4 -29Z"), o=.8), dict(L("#ffffff", "M134 -14C143 -13 150 -7 152 1C153 6 148 6 146 2C143 -4 139 -7 133 -8C129 -9 130 -14 134 -14Z"), o=.8)],
    "star": [L("#ffffff", "M0 -46C4 -12 12 -4 46 0C12 4 4 12 0 46C-4 12 -12 4 -46 0C-12 -4 -4 -12 0 -46Z")],
    "starGlow": [L("#4de686", "M0 -60C6 -16 16 -6 60 0C16 6 6 16 0 60C-6 16 -16 6 -60 0C-16 -6 -6 -16 0 -60Z")],
    "pocket": [L("#085747", "M545 762L603 757L606 838C590 846 566 846 551 840Z"), L("#0a6651", "M549 772L599 768L602 834C588 840 568 840 555 835Z")],
}

# hand sprites: base point, forearm direction (deg) and width measured on the traced art
FOREARM = 80
def hand(n, x, y, rot, w, tip): return {"x": x, "y": y, "rot": rot, "s": round(FOREARM / w, 4), "tip": tip, "layers": T["hands"][n]}
hands = {"palm": hand("palm", 464, 648, -97.6, 171, [250, 200]), "grip": hand("grip", 207, 614, -70, 188, [336, 250]),
         "pinch": hand("pinch", 81, 512, -34, 167, [545, 168]), "wipe": hand("wipe", 83, 369, -45, 152, [540, 90]),
         "fist": hand("fist", 160, 476, -42, 172, [400, 200]), "bino": hand("bino", 76, 507, -49, 140, [480, 200])}

# ------------------------------------------------------------------ channels: [rest value, spring freq (rad/s), damping, isAngle]
BODY, HEAD, ARM, FACE, FAST, CAPE = (7.4, .84), (8.8, .8), (8.2, .82), (13, .95), (16, 1), (5.2, .7)
C = {}
def chan(spring, angle=0, **kv):
    for k, v in kv.items(): C[k] = [v, spring[0], spring[1], angle]
chan((5.8, 1), camX=512, camY=512, camZ=1)
chan(BODY, rootX=0, rootY=0, squash=1, shY=0, legs=0)
chan(BODY, 1, rootR=0, lean=0)
chan(HEAD, headX=0, headY=0, faceX=0, faceY=0, headS=1)
chan(HEAD, 1, headR=0)
for s in "LR":
    chan(ARM, **{f"l1{s}": 215, f"l2{s}": 215, f"fat{s}": .8, f"hs{s}": 1})
    chan(ARM, 1, **{f"a1{s}": 100, f"a2{s}": 96, f"h{s}": 0})
    chan(BODY, **{f"g1{s}": 230, f"g2{s}": 210}); chan(BODY, 1, **{f"t1{s}": 90, f"t2{s}": 90, f"f{s}": 0})
chan(FACE, eye=1, happy=0, lookX=0, lookY=0, browY=0, browA=0, browD=0, mW=1, mC=.8, mO=0, mT=1, mX=0)
chan(FAST, blink=0)
chan(ARM, grabL=0, grabR=0)
chan(FAST, lens=1, shine=0)
chan((11, .66), pBino=0, pGlass=0, pLoupe=0, pSheet=0, pCable=0, pBox=0, quest=0, tickL=0, tickR=0)
chan(FAST, drop=0, dropX=0, dropY=0, spark=0, speed=0, confetti=0)
chan(CAPE, capeW=640, capeL=600, capeX=0, capeA=1, hairX=0, hairY=0, hairA=3)
chan(CAPE, 1, capeR=0)
chan((4, 1), capeF=.4, hairF=.35, fxF=0)

# ------------------------------------------------------------------ choreography
# value | {"v": base, "k": [[time, value, ease?]...], "o": [[amplitude, cycles per loop, phase]...]}
K = lambda *k, **o: {"k": [list(x) for x in k], **({"o": o["o"]} if "o" in o else {})}
O = lambda v, *o: {"v": v, "o": [list(x) for x in o]}
BLINK = lambda *ts: K([0, 0], *[p for t in ts for p in ([t, 0], [t + .07, 1], [t + .11, 1], [t + .21, 0])])
both = lambda **kv: {k + s: v for k, v in kv.items() for s in "LR"}

S = {}
S["idle"] = dict(dur=6, label="Accueil", phrase="Bonjour ! Prenez votre ordonnance en photo.", extra=True, handL="fist", handR="fist", ch={
    "rootY": O(0, (3, 2, 0)), "headY": O(0, (2.5, 2, .12)), "headR": O(0, (1.6, 1, 0)), "faceX": K([0, 0], [1.6, 0], [2.1, .32], [3.4, .32], [4, -.22], [5, -.22], [5.6, 0], [6, 0]),
    "lookX": K([0, 0], [1.5, 0], [1.7, .8], [3.3, .8], [3.6, -.7], [5, -.7], [5.3, 0], [6, 0]), "blink": BLINK(.9, 3.45, 5.2),
    "mC": 1, "mX": .5, "a1L": O(104, (1.2, 2, .1)), "a1R": O(104, (1.2, 2, .1)), "a2L": 97, "a2R": 97, "capeF": .5, "shY": O(0, (2, 2, .05))})

S["start"] = dict(dur=3.2, label="Début de recherche", at=0, phrase="C’est parti, j’envoie votre demande !", handL="fist", handR="pinch", ch={
    "camZ": .84, "camY": 548, "camX": 520,
    "rootR": O(5, (1.2, 2, 0)), "rootY": O(8, (9, 4, .25)), "rootX": O(0, (5, 2, .1)), "squash": O(1, (.012, 4, 0)),
    "headR": O(-3, (1.5, 2, .3)), "faceX": K([0, .55], [1.1, .55], [1.4, -.1], [2.3, -.1], [2.6, .55], [3.2, .55]),
    "lookX": K([0, .9], [1, .9], [1.25, 0], [2.3, 0], [2.5, .9], [3.2, .9]), "blink": BLINK(1.12, 2.4), "browA": -9, "browY": 2, "mW": 1.05, "mC": 1.7, "mO": .55,
    "a1L": O(138, (5, 2, 0)), "l1L": 178, "a2L": O(42, (5, 2, .1)), "l2L": 140, "hL": 14, "fatL": .84,
    "a1R": O(208, (4, 2, .2)), "l1R": 172, "a2R": O(282, (6, 2, .3)), "l2R": 196, "hR": O(-8, (5, 2, .45)), "fatR": .86,
    "pSheet": 1, "speed": 1, "fxF": .94, "capeR": O(60, (4, 2, 0)), "capeL": 800, "capeW": 330, "capeA": 2.1, "capeF": 1.25, "hairX": -15, "hairA": 5, "hairF": 1.25})

S["search"] = dict(dur=6, label="Vers 10 s", at=10, phrase="Je fais le tour du quartier pour vous !", handL="bino", handR="bino", ch={
    "headR": K([0, 0], [.5, 0], [1.3, -4, "io"], [2.5, -4], [3.4, 4], [4.8, 4], [5.6, 0], [6, 0]), "faceX": K([0, 0], [.45, 0], [1.25, -1], [2.5, -1], [3.35, 1], [4.8, 1], [5.55, 0], [6, 0]),
    "lean": K([0, 0], [.55, 0], [1.4, -2.6], [2.5, -2.6], [3.5, 2.6], [4.8, 2.6], [5.7, 0], [6, 0]), "rootY": O(0, (3, 3, 0)), "headY": O(0, (2, 3, .1)),
    **both(a1=O(188.6, (1.6, 3, .1)), l1=172, a2=299, l2=196, fat=1.0), "grabL": 1, "grabR": 1, "pBino": 1, "shY": O(-2, (2, 3, 0)),
    "browA": K([0, -4], [1.3, -4], [1.5, 2], [2.3, 2], [2.5, -4], [3.4, -4], [3.6, 2], [4.6, 2], [4.8, -4], [6, -4]), "browY": K([0, 0], [1.35, 0], [1.55, -9, "back"], [2.3, -9], [2.5, 0], [3.45, 0], [3.65, -9, "back"], [4.6, -9], [4.8, 0], [6, 0]),
    "mW": 1, "mC": 1.8, "mO": K([0, .75], [1.35, .6], [1.6, 1, "back"], [2.4, .75], [3.45, .6], [3.7, 1, "back"], [4.7, .75], [6, .75]),
    "tickL": K([0, 0], [1.45, 0], [1.7, 1, "back"], [2.3, 1], [2.5, 0], [6, 0]), "tickR": K([0, 0], [3.55, 0], [3.8, 1, "back"], [4.6, 1], [4.8, 0], [6, 0]),
    "hairX": K([0, 0], [.7, 4], [1.5, -3], [2.6, -2], [3, -7], [3.7, 4], [4.9, 2], [5.4, 5], [6, 0]), "capeF": .5, "capeA": 1.2, "eye": 1})

S["verify"] = dict(dur=6, label="Vers 30 s", at=30, phrase="Les pharmaciens vérifient leurs étagères…", handL="fist", handR="grip", ch={
    "camZ": K([0, 1.0], [1, 1.24, "io"], [3.6, 1.28], [4.9, 1.24], [6, 1.0]), "camY": K([0, 500], [1, 398], [4.9, 398], [6, 500]), "camX": K([0, 520], [1, 540], [4.9, 540], [6, 520]),
    "lean": K([0, 0], [1, 2], [2.8, 2], [3.3, -1], [4.9, -1], [6, 0]), "headR": K([0, 0], [1, 5], [2.7, 5], [3.3, -3], [4.8, -3], [6, 0]), "headS": K([0, 1], [1, 1.04], [4.9, 1.04], [6, 1]), "headY": O(0, (2, 3, 0)),
    "faceX": K([0, 0], [1, .15], [2.7, .15], [3.3, -.12], [4.8, -.12], [6, 0]), "lookX": K([0, 0], [1, 0], [1.3, -.8], [1.9, -.8], [2.1, .8], [2.8, .8], [3.2, 0], [3.9, 0], [4.1, .6], [4.7, .6], [5, 0], [6, 0]), "lookY": K([0, 0], [3.1, 0], [3.3, .6], [4.7, .6], [5, 0], [6, 0]),
    "a1R": O(161, (1.8, 3, 0)), "l1R": 226, "a2R": O(297, (1.2, 3, .1)), "l2R": 246, "hR": K([0, 18], [1, 18], [1.9, 21], [2.8, 15], [3.5, 20], [4.8, 16], [6, 18]), "fatR": .98, "hsR": 1.04,
    "pLoupe": .94, "eye": 1.08, "blink": BLINK(2, 4.95), "browA": 0, "browD": .8, "browY": -7, "mW": .72, "mC": K([0, .9], [2.8, .9], [3.1, .3], [4.7, .3], [5, .9], [6, .9]), "mX": .7, "capeF": .5})

S["effort"] = dict(dur=4.8, label="Vers 2 min", at=120, phrase="Ça prend un peu plus de temps, je ne lâche rien !", handL="wipe", handR="fist", ch={
    "headR": K([0, 3], [.7, 3], [1.7, -4], [2.3, -4], [2.9, 0], [4, 0], [4.8, 3]), "lean": K([0, 1], [1.7, -1.5], [2.9, 0], [4.8, 1]), "rootY": O(3, (5, 4, 0)), "shY": O(0, (6, 4, .05)), "headY": O(0, (4, 4, .12)),
    "a1L": K([0, 203], [.5, 205], [1.6, 197], [2.3, 197], [2.9, 200], [4.8, 203]), "l1L": K([0, 196], [.5, 190], [1.6, 214], [2.3, 214], [4.8, 196]),
    "a2L": K([0, 306], [.5, 308], [1.6, 291], [2.2, 291], [3, 303], [4.8, 306]), "l2L": K([0, 300], [.5, 306], [1.6, 274], [2.3, 274], [4.8, 300]), "hL": K([0, 6], [.5, 8], [1.6, 22], [2.2, 22], [3, 6], [4.8, 6]), "fatL": .94,
    "a1R": O(112, (2, 4, .1)), "l1R": 205, "a2R": K([0, 285], [2.5, 285], [2.9, 268, "back"], [3.2, 282], [3.5, 268], [3.9, 285], [4.8, 285]), "l2R": 168, "hR": -4, "fatR": .9,
    "eye": K([0, .75], [.4, .55], [1.8, .55], [2.4, 1], [4.4, 1], [4.8, .75]), "blink": BLINK(2.35), "browA": K([0, -3], [1.8, 2], [2.5, -13, "back"], [4.2, -13], [4.8, -3]), "browY": K([0, 1], [2.5, 5], [4.8, 1]), "browD": 0,
    "mW": 1, "mC": 1.5, "mO": K([0, .4], [1.8, .32], [2.5, .55], [4.2, .55], [4.8, .4]), "mT": 2.4, "mX": .4,
    "drop": K([0, 0], [.1, 0], [.5, 1, "back"], [1.7, 1], [2.2, 1], [2.6, 0], [4.8, 0]), "dropX": K([0, 0], [1.4, 4], [2.5, 70, "out"], [2.8, 70], [2.81, 0], [4.8, 0]), "dropY": K([0, 0], [1.4, 34], [1.9, 14], [2.5, 60, "in"], [2.8, 60], [2.81, 0], [4.8, 0]),
    "capeF": .625, "hairA": 3.5})

S["extend"] = dict(dur=4, label="Recherche élargie", phrase="Je vais voir un peu plus loin !", handL="fist", handR="fist", ch={
    "camZ": .55, "camX": O(800, (10, 1, .1)), "camY": O(880, (16, 1, 0)), "legs": 1,
    "rootR": O(58, (2, 1, .25), (.8, 2, 0)), "rootX": 0, "rootY": O(0, (5, 2, .3)), "headR": O(-40, (2, 1, .4)), "faceX": .85, "faceY": -.1, "headY": 6,
    "a1R": O(256, (1.5, 2, 0)), "l1R": 205, "a2R": O(262, (2, 2, .1)), "l2R": 225, "hR": 4, "fatR": .82, "hsR": 1.12,
    "a1L": O(112, (2, 2, .2)), "l1L": 180, "a2L": O(60, (3, 2, .3)), "l2L": 165, "hL": 6, "fatL": .82,
    "t1L": O(98, (3, 2, 0)), "g1L": 250, "t2L": O(112, (5, 2, .15)), "g2L": 215, "fL": 92, "t1R": O(72, (3, 2, .5)), "g1R": 215, "t2R": O(128, (6, 2, .6)), "g2R": 205, "fR": 96,
    "browA": -11, "browY": 3, "mW": 1, "mC": 1.8, "mO": .35, "mT": 1.6, "mX": .6, "lookX": .8, "blink": BLINK(1.3, 3.1),
    "capeR": O(26, (5, 1, .2)), "capeL": 1000, "capeW": 330, "capeA": 3.4, "capeF": 1.5, "capeX": -10, "hairX": -14, "hairY": 16, "hairA": 6, "hairF": 1.5, "speed": 1, "fxF": 1.25})

S["empty"] = dict(dur=5, label="Aucun résultat", phrase="Rien pour l’instant. On élargit la recherche ?", handL="palm", handR="palm", ch={
    "camZ": .82, "camY": 545, "shY": K([0, 0], [.35, 6], [.75, -24, "back"], [2.6, -22], [3.2, 0], [5, 0]), "headR": K([0, 0], [.8, 7], [2.6, 6], [3.3, -2], [5, 0]), "headY": K([0, 0], [.4, 4], [.8, 7], [2.6, 7], [3.2, 0], [5, 0]), "rootY": O(0, (2.5, 2, 0)),
    **both(a1=K([0, 105], [.35, 102], [.8, 112, "back"], [2.6, 111], [3.2, 105], [5, 105]), l1=226, a2=K([0, 266], [.35, 271], [.8, 254, "back"], [2.6, 255], [3.2, 265], [5, 266]), l2=K([0, 178], [.35, 168], [.8, 204, "back"], [2.6, 202], [3.2, 178], [5, 178]), h=K([0, 8], [.35, 16], [.85, 0, "back"], [2.6, 1], [3.3, 9], [5, 8]), fat=.86),
    "browA": 15, "browY": K([0, -3], [.8, -10, "back"], [2.6, -9], [3.2, -3], [5, -3]), "eye": .92, "lookX": K([0, 0], [.7, -.5], [2.4, -.5], [2.8, 0], [5, 0]), "lookY": K([0, 0], [.7, .4], [2.4, .4], [2.8, -.1], [5, 0]), "blink": BLINK(.55, 2.6, 4.2),
    "mW": .95, "mC": K([0, .9], [.8, .6], [2.4, .65], [3, 1.2], [4.6, 1.2], [5, .9]), "mX": .5, "faceX": K([0, 0], [.8, -.15], [2.6, -.15], [3.2, 0], [5, 0]), "capeF": .4})

S["offline"] = dict(dur=5, label="Pas de connexion", phrase="Oups, je n’ai plus de réseau !", handL="pinch", handR="pinch", ch={
    "headR": K([0, -4], [1.2, -4], [1.9, 0], [2.3, 0], [2.55, 5, "back"], [4.3, 4], [5, -4]), "faceY": K([0, .5], [2.2, .6], [2.6, -.1], [4.2, 0], [5, .5]), "faceX": K([0, -.15], [1.1, .2], [2, 0], [5, -.15]), "rootY": K([0, 0], [2.3, 2], [2.5, -9, "out"], [2.8, 0], [5, 0]),
    **both(a1=K([0, 126], [1.2, 126], [1.7, 133], [2, 122, "in"], [2.45, 122], [2.65, 133, "back"], [3.4, 126], [5, 126]), l1=226, a2=K([0, 326], [1.2, 326], [1.7, 319], [2, 332, "in"], [2.45, 332], [2.65, 314, "back"], [3.4, 326], [5, 326]), l2=K([0, 112], [1.2, 112], [1.7, 100], [2, 147, "in"], [2.42, 147], [2.62, 92, "back"], [3.4, 112], [5, 112]), h=O(8, (2, 2, 0)), fat=.92),
    "pCable": 1, "spark": K([0, 0], [2.36, 0], [2.42, 1, "out"], [2.8, 0], [5, 0]), "quest": K([0, 0], [2.75, 0], [3.1, 1, "back"], [4.4, 1], [4.65, 0], [5, 0]),
    "lookX": K([0, -.8], [.5, -.8], [.7, .8], [1.3, .8], [1.6, 0], [5, -.8]), "lookY": K([0, .8], [2.3, .9], [2.6, 0], [4.4, 0], [5, .8]), "blink": BLINK(.52, 2.42, 3.6),
    "browA": K([0, 11], [1.6, 4], [2.3, 4], [2.55, 17, "back"], [4.4, 16], [5, 11]), "browY": K([0, -2], [2.3, 0], [2.55, -13, "back"], [4.4, -9], [5, -2]), "eye": K([0, 1], [2.35, .9], [2.55, 1.18, "back"], [3.4, 1.05], [5, 1]),
    "mW": K([0, .85], [2.3, .8], [2.55, .6], [3.3, .8], [5, .85]), "mC": K([0, -.6], [1.6, .3], [2.3, .3], [2.55, -.8], [5, -.6]), "mO": K([0, 0], [2.4, 0], [2.55, .6, "back"], [3, .45], [3.25, 0], [5, 0]), "mT": 0, "mX": -.4,
    "hairY": K([0, 0], [2.38, 0], [2.5, -20, "out"], [3, 0], [5, 0]), "hairX": 0, "capeF": .4})

S["found"] = dict(dur=4, label="Médicament trouvé", phrase="Trouvé ! Votre pharmacie vous attend.", extra=True, handL="fist", handR="pinch", ch={
    "camZ": .82, "camY": 540, "rootY": K([0, 0], [.18, 14], [.45, -44, "out"], [.8, 6, "in"], [.98, 0], [2, 0], [2.18, 10], [2.45, -30, "out"], [2.8, 5, "in"], [2.98, 0], [4, 0]), "squash": K([0, 1], [.18, .965], [.42, 1.03], [.8, .97], [1, 1], [2, 1], [2.18, .975], [2.42, 1.02], [2.8, .98], [3, 1], [4, 1]),
    "headR": O(0, (4, 2, 0)), "faceX": .1,
    "a1L": O(216, (5, 2, 0)), "l1L": 172, "a2L": O(287, (8, 2, .15)), "l2L": 182, "hL": -5, "fatL": .86, "a1R": O(190, (4, 2, .2)), "l1R": 175, "a2R": O(272, (5, 2, .3)), "l2R": 180, "hR": -4, "fatR": .86,
    "happy": K([0, 1], [1.5, 1], [1.62, 0], [2.9, 0], [3.02, 1], [4, 1]), "browY": -9, "browA": 3, "mW": 1.08, "mC": 2.1, "mO": .95, "pBox": 1, "confetti": 1, "fxF": .5,
    "hairY": K([0, 0], [.2, 6], [.5, -8], [.8, 12], [1.2, 0], [2.2, 5], [2.5, -6], [2.8, 9], [3.2, 0], [4, 0]), "capeF": .75, "capeA": 1.8, "capeW": 720, "capeL": 700})

BROW_LIFT = -30
rnd = lambda x: round(x, 4) if isinstance(x, float) else x
def norm(c):
    if not isinstance(c, dict): return {"v": c}
    if "k" in c:
        c = dict(c); ks = []
        for k in c["k"]:
            if ks and abs(ks[-1][0] - k[0]) < 1e-6: ks[-1] = k
            else: ks.append([rnd(k[0])] + k[1:])
        c["k"] = ks
    return c

def shifted(c, d):
    """Same track, moved by d."""
    c = json.loads(json.dumps(norm(c)))
    if "k" in c: c["k"] = [[k[0], round(k[1] + d, 4)] + k[2:] for k in c["k"]]
    else: c["v"] = c.get("v", 0) + d
    return c


# ------------------------------------------------------------------ alternative look: the binoculars never leave his eyes
# Emotion moves to the brows (lifted clear of the binoculars), the mouth and the lenses (iris follows the gaze, light can fail).
HOLD = {"a1L": O(188.6, (1.6, 2, .1)), "l1L": 172, "a2L": 299, "l2L": 196, "hL": 0, "fatL": 1.0, "grabL": 1}
B = {n: {"ch": {"pBino": 1}} for n in S}
B["idle"] = dict(handL="bino", ch={**HOLD, "a1R": O(140, (2, 2, .1)), "l1R": 200, "a2R": O(14, (2, 2, .2)), "l2R": 140, "hR": 16, "fatR": .86, "mC": 1.5, "mO": K([0, 0], [1.7, 0], [2.1, .45, "back"], [3.2, .4], [3.6, 0], [6, 0]),
    "browY": K([0, 0], [1.7, 0], [2, -7, "back"], [3.3, -7], [3.7, 0], [6, 0]), "tickR": K([0, 0], [1.9, 0], [2.2, 1, "back"], [3, 1], [3.25, 0], [6, 0])})
B["start"] = dict(handL="bino", ch={**HOLD, "mO": .8, "headR": O(-2, (1.5, 2, .3))})
B["search"] = dict(ch={"lens": O(.9, (.1, 6, 0)), "lookX": K([0, 0], [.4, 0], [.9, -1], [2.5, -1], [3, 1], [4.8, 1], [5.4, 0], [6, 0])})
B["verify"] = dict(handL="bino", ch={**HOLD, "headR": K([0, 0], [1, 4], [2.7, 4], [3.3, 1.5], [4.8, 1.5], [6, 0]), "lean": K([0, 0], [1, 2], [4.9, 2], [6, 0]), "faceX": K([0, 0], [1, .12], [2.7, .12], [3.3, .04], [4.8, .04], [6, 0]), "l2R": 266, "mC": K([0, 1], [2.8, 1], [3.1, .4], [4.7, .4], [5, 1], [6, 1]), "mO": K([0, 0], [3, 0], [3.3, .4, "back"], [4.4, .35], [4.8, 0], [6, 0]), "mT": .5})
B["effort"] = dict(ch={"lens": K([0, .8], [1.8, .72], [2.4, 1, "back"], [4.2, 1], [4.8, .8])})
B["extend"] = dict(ch={"mO": .7})
B["empty"] = dict(ch={"lens": K([0, 1], [.6, 1], [1, .72], [2.6, .72], [3.2, 1], [5, 1]), "mC": K([0, .9], [.8, .75], [2.4, .8], [3, 1.4], [4.6, 1.4], [5, .9])})
B["offline"] = dict(ch={"lens": K([0, .45], [2.36, .45], [2.42, 1, "out"], [2.52, .15], [2.62, .85], [2.74, .1], [2.9, .1], [3.4, .45], [5, .45]), "mO": K([0, 0], [2.4, 0], [2.55, .7, "back"], [3.2, .55], [3.5, 0], [5, 0]), "mC": K([0, -.7], [1.6, .3], [2.3, .3], [2.55, -1], [5, -.7])})
B["found"] = dict(ch={"lens": O(.95, (.05, 4, 0))})
for n, b in B.items():
    b["ch"]["pBino"] = 1
    b["ch"]["browY"] = shifted(b["ch"].get("browY", S[n]["ch"].get("browY", 0)), BROW_LIFT)

# ------------------------------------------------------------------ official look: the mint glasses, in every state (character bible)
# Poses stay as they are; the brows lift a little to clear the frame and the lens catches the light on his proud moments.
G = {n: {"ch": {"pGlass": 1, "browY": shifted(S[n]["ch"].get("browY", 0), -9)}} for n in S}
SHINE = lambda t, dur: K([0, 0], [t, 0], [t + .22, 1, "back"], [t + .62, 0, "in"], [dur, 0])
for n, t in (("idle", 2.3), ("start", 1.7), ("effort", 2.7), ("extend", 1.5), ("found", 1.75)): G[n]["ch"]["shine"] = SHINE(t, S[n]["dur"])
LOOKS = {"glasses": G, "binoculars": B}

for n, s in [*S.items(), *G.items(), *B.items()]:
    s.setdefault("dur", S[n]["dur"])
    for c in s["ch"]: assert c in C, (n, c)
    s["ch"] = {k: norm(v) for k, v in s["ch"].items()}
    for k, v in s["ch"].items():
        ks = v.get("k")
        if ks:
            assert all(a[0] < b[0] for a, b in zip(ks, ks[1:])), (n, k, "keys out of order")
            assert ks[0][0] == 0 and abs(ks[-1][0] - s["dur"]) < 1e-6 or ks[0][1] == ks[-1][1], (n, k, "loop does not close")
            assert ks[0][1] == ks[-1][1], (n, k, "first and last key differ")
        for o in v.get("o", []): assert o[1] == int(o[1]), (n, k, "oscillator must close the loop")
    if s is not S[n]: del s["dur"]; continue
    for k in ("capeF", "hairF", "fxF"):
        f = s["ch"].get(k, {"v": C[k][0]})["v"]
        s["ch"][k] = {"v": round(round(f * s["dur"]) / s["dur"], 6)}   # whole cycles per loop -> seamless bakes

rig = {"version": 1, "size": 1024, "parts": parts, "hands": hands, "channels": C, "states": S, "looks": LOOKS}
os.makedirs(f"{ROOT}/rig", exist_ok=True)
blob = json.dumps(rig, ensure_ascii=False, separators=(",", ":"))
open(f"{ROOT}/rig/rig.json", "w").write(blob)
open(f"{ROOT}/01-svg-mascot/rig.js", "w").write("window.PHARMA_RIG=" + blob + ";")          # lets the demo run from file://
if os.path.isdir(f"{ROOT}/02-flutter-mascot/assets"):
    open(f"{ROOT}/02-flutter-mascot/assets/rig.json", "w").write(blob)
print("rig.json", os.path.getsize(f"{ROOT}/rig/rig.json") // 1024, "KB;", len(S), "states;", len(C), "channels; question parts:", len(parts["question"]), "logo parts:", len(parts["logo"]))
