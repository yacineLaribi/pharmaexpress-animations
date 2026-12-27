# Pharma Express: animated mascot

One vector character that acts out what the app is doing while it looks for a medicine.
Seven states come from `poses mascotte pharma express.pdf`; two are additions.

| Id | When (from the brief) | What he does | Line |
|---|---|---|---|
| `start` | Début de recherche | Raises the prescription, cape in the wind, ready to dash | C’est parti, j’envoie votre demande ! |
| `search` | Vers 10 s | Scans left and right with the binoculars | Je fais le tour du quartier pour vous ! |
| `verify` | Vers 30 s, when pharmacies get the notification | Leans into the screen with the magnifying glass | Les pharmaciens vérifient leurs étagères… |
| `effort` | Vers 2 min | Wipes his forehead, then a determined smile and fist | Ça prend un peu plus de temps, je ne lâche rien ! |
| `extend` | Recherche élargie | Flies, cape streaming | Je vais voir un peu plus loin ! |
| `empty` | Aucun résultat | Shrugs, small sorry smile | Rien pour l’instant. On élargit la recherche ? |
| `offline` | Pas de connexion | Tries to plug two cable ends together; it sparks, "?" | Oups, je n’ai plus de réseau ! |
| `idle` | *Addition:* home screen | Breathes, blinks, looks around | Bonjour ! Prenez votre ordonnance en photo. |
| `found` | *Addition:* medicine found | Jumps with a medicine box, confetti | Trouvé ! Votre pharmacie vous attend. |

The lines for `idle` and `found` were written for this project and need the team's approval.

## Looks

| Look | Status | |
|---|---|---|
| `glasses` | **Official, default everywhere** | The asymmetric mint glasses from `Ph caractere.pdf`, in every state. He lifts the binoculars only for `search` |
| `binoculars` | Alternative | The binoculars never leave his eyes, as in `super.svg`. Brows, mouth and lens light carry the emotion |
| `open-face` | Not official | No glasses. Do not publish without the brand owner's approval |

All looks share the same art, timing and engine; `glasses` and `binoculars` are small sets of overrides, `G[...]` and `B[...]` in `tools/build_rig.py`.

## Folders

| Folder | Technique | Use it for |
|---|---|---|
| [`01-svg-mascot`](01-svg-mascot/README.md) | Live SVG, `<pharma-mascot>` web component, one standalone `.svg` per state | Website, and reviewing motion: open `index.html` |
| [`02-flutter-mascot`](02-flutter-mascot/README.md) | Native Flutter widget, no third-party packages | **The mobile app** |
| [`03-prerendered-webp`](03-prerendered-webp/README.md) | Transparent looping WebP | Places that only accept an image |
| `rig/rig.json` | Art, poses and choreography (generated) | Shared by 01 and 02 |
| `tools` | Scripts that build everything above | Changing the art or the motion |
| [`reference`](reference/BRAND.md) | Brand notes and pose references | Background |

## How it works

The supplied SVGs are auto-traced: up to 1,119 loose shapes, with no layers, so an arm cannot be moved on its own.
The mascot was therefore rebuilt as a rig:

1. **Traced parts.** Hair, ears, beard, collar, scrubs and six hands, as flat Bézier shapes. The coat logo is the original vector.
2. **Computed parts.** Sleeves, legs, cape, eyes and mouth are calculated every frame, so they bend instead of being swapped.
3. **83 channels** (arm angles, brow angle, cape wind…). A pose is a set of numbers and a state is a short loop of them.
4. **Spring transitions.** When the state changes, the new loop starts at once and the distance from the old pose fades out on a spring. There is no cut or cross-fade between clips, and it can be interrupted at any time.

## Changing something

| To change | Edit | Then run |
|---|---|---|
| A pose, timing, expression or line | `S[...]`, or `G[...]` / `B[...]` for one look, in `tools/build_rig.py` | the commands below |
| Transition speed | the spring presets in `tools/build_rig.py` | the commands below |
| A traced shape | `tools/trace_parts.py`, then run it (needs `potracer`, `scipy`, `numpy`, `pillow`) | the commands below |
| Drawing logic | **both** `mascot-engine.js` and `engine.dart` | the commands below |

```bash
python3 tools/build_rig.py              # rig.json, copied to 01 and 02
node tools/make_parity_fixture.js       # what Flutter must match
node tools/build_standalone.js          # 01/standalone/*.svg
python3 tools/render_webp.py            # 03/*.webp (about a minute), add --look binoculars or --look open-face
cd 02-flutter-mascot && flutter test
```

A line lives in two places: `build_rig.py` and `mascot_state.dart`. A test fails if they differ.
`tools/trace_parts.py` must have been run once before `build_rig.py` on a fresh clone, because `tools/build/` is not committed.
