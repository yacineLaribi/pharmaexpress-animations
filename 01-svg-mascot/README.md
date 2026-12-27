# 01: SVG mascot

Open `index.html` in a browser (no server needed). Pick a state, or press **Simuler une recherche** to watch a whole search.

## On a web page

```html
<script src="mascot-engine.js"></script>
<script src="rig.js"></script>
<script src="pharma-mascot.js"></script>

<pharma-mascot id="m" state="start" style="width:320px"></pharma-mascot>
<script>
  m.state = 'search';                                             // change at any time
  m.addEventListener('statechange', e => console.log(e.detail.phrase));
</script>
```

| Attribute | Effect |
|---|---|
| `state` | Any id from the main README |
| `look` | `glasses` (default, official), `binoculars` or `open-face` (not official) |
| `speed` | Playback speed, default 1 |
| `paused` | Freezes the pose |

With "reduce motion" on in the system settings, he holds a still pose for each state.

## Standalone files

`standalone/<state>.svg` (official glasses) and the `binoculars/` and `open-face/` folders each contain one looping state with everything embedded. They use a script, so they animate when
opened directly or through `<object>`/`<iframe>`, **not** in `<img>`. For `<img>`, use the WebP files in folder 03.

## Files

| File | Role |
|---|---|
| `mascot-engine.js` | Evaluates channels, runs transitions, returns draw operations. No DOM, also runs in Node |
| `pharma-mascot.js` | Web component that writes those operations to SVG paths |
| `rig.js` | Generated copy of `rig/rig.json`. Do not edit |
