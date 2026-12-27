# 03: Pre-rendered WebP

One transparent, looping file per state, 360 x 360 at 20 images per second, for places that only accept an image
(web `<img>`, some chat tools, a CMS). The files here are the official look with glasses; `binoculars/` and `open-face/`
hold the other two.

In the app, use folder 02 instead: each look totals more than 10 MB against 128 KB for the rig, run at 20 images per second, and
cut when the state changes.

```bash
python3 tools/render_webp.py                          # all states
python3 tools/render_webp.py found --size 512 --fps 25
python3 tools/render_webp.py --look binoculars
```

Needs Node, Google Chrome and Pillow.
