---
name: splat-scenes
description: Sculpt and bake Gaussian splat pixel art with ink-studio. Use for the standalone WebGPU player, stills, GIFs, loop seams, depth order, palette errors or differences between the live scene and baked file.
---

# Splat scenes

Build a 3D composition that reads at its display size and stays coherent through
rotation and motion. These Gaussian splats are [sculpted in code](references/splats.md)
with ink-studio, lit offline and drawn as pixel art. The kit stores the palette,
geometry and motion in one file. For an existing bake, start with the requested
export, player or [Phoenix integration](../splat-scenes-phoenix/SKILL.md).

## Setup

Run examples from this skill's folder with Node 18 or newer. If you only have the
instructions, get the [complete folder](https://github.com/regents-ai/ash-template/tree/main/skills/splat-scenes)
or review and run its [get.mjs](https://raw.githubusercontent.com/regents-ai/ash-template/main/skills/splat-scenes/get.mjs)
with the destination path, e.g. `node get.mjs /abs/path/splat-scenes`.

Use a writable checkout of [ink-studio](https://github.com/siliconjungle/shapeshift-labs-ink-studio).
It builds `dist/standalone.js` on first use. Record the commit for reproducibility.
The [toolkit notes](references/ink-studio.md) cover `22c23d8`. To get a fresh copy
and check the example, substitute your paths below.

```sh
mkdir -p /abs/path/ink-studio
curl -fsSL -o /abs/path/ink-studio.tar.gz https://github.com/siliconjungle/shapeshift-labs-ink-studio/archive/HEAD.tar.gz
gzip -dc /abs/path/ink-studio.tar.gz | git get-tar-commit-id
tar xzf /abs/path/ink-studio.tar.gz -C /abs/path/ink-studio --strip-components 1
node /abs/path/ink-studio/cli/ink-studio.js stats /abs/path/ink-studio/examples/sculpt.js
```

The standalone player alone needs `npm install --prefix player` for `vgpu` and
`@vgpu/wgsl` at 0.6.0. Install and run from a writable copy when the skill is
shared. Browser checks also need Playwright there and a WebGPU-capable browser.

## Compose at stage size

Write a CommonJS `.js` scene exporting a function of the toolkit that returns
`{ id, name, seed, build(seed) }`. The [scene skeleton](references/ink-studio.md)
covers lighting, rigging, `S.bake()` for solids, hand-placed splats, cloth and
`B.finish({ cam, detail, radius, ... })`. For procedural variations, see
[seeded scenes](references/random-scenes.md).

Preview the subject at its opening angle and from the sides. Choose the grid for
the smallest detail the viewer must recognize. At stage height `h`, the opening
art pixel spans `round(h / (0.6887 × detail × dist))` screen pixels, clamped to
1–18. On a 1440 × 960 stage, `detail: 31` and `dist: 15` give 480 × 320 art
pixels. At the target, one world unit covers roughly `detail` art pixels. Allow
about six for a capital letter and twenty for a face. See [recipes](references/recipes.md)
for sizes, palette ramps, glass, interiors, backdrops and substitutes for unsupported
effects.

```sh
node /abs/path/ink-studio/cli/ink-studio.js render scenes/my-scene.js --w 1440 --h 960 --px1 --t 120 --out /abs/path/opening.png
```

Here `120` seconds matches the start after 15 eight-second warm-up loops. Use
`turn` or vary `--yaw`, `--pitch`, `--t`, `--zoom` and `--target` for closer inspection.

## Fit the file

The [format](references/format.md) supports baked solids and glass, splats,
flames, motes, eight motion kinds, rigid parts, one cloth, fog, outline, contact
shade and dither. It cannot reproduce live lighting, skies, water simulation,
per-pixel looks, bones, puppets, arbitrary particles or camera zoom. Use the
toolkit's 38° field of view. A custom angle can be lost silently.

The bake allows **256 each** of colours (255 for GIF), parts, styles and motions.
A style combines density, kind, flags and part. Ten densities across 30 parts
can require 300 styles. Reuse densities and motion ranges and separate only
moving parts. The studio's 48-colour and 150,000-splat warnings describe its own
pages. Measure cost on the intended player.

## Close the loop

Choose a length `L` in whole thirtieths of a second. All movement should continue
smoothly when playback wraps, including in a fixed-camera view.

- For per-splat motion, return `loopable(W, 8)` from `build` with
  `const loopable = require('/abs/path/splat-scenes/kit/loop.cjs')`. Use the
  same length in the bake. The helper fits speeds to whole cycles and minimizes
  the residual sway.
- For `K.rig` parts, use periodic motion such as `sin(2π k t / L)` with integer
  `k`. Check the baker's displacement for every moving part.
- The baker records cloth on the 16th loop and can finish with a visible seam.
  Require `cloth:` displacement below `0.5 / detail` world units, half an art
  pixel at the target. Use periodic wind in place of `K.xpbd.gust` and adjust
  cloth weight, wind and `damp`. Try several values because the error can rise
  again. The GIF check alone can miss a cloth jump.

## Bake and verify

Set `INK_STUDIO` on each kit invocation. Use `out/` or an external output folder.
For a pipeline issue, `examples/sculpt.js` and `examples/cloth.js` in ink-studio
isolate static and moving scenes.

```sh
env INK_STUDIO=/abs/path/ink-studio node kit/bake.cjs scenes/my-scene.js 8 out/my-scene/scene.bin
env INK_STUDIO=/abs/path/ink-studio node kit/verify.cjs scenes/my-scene.js out/my-scene/scene.bin out/my-scene/reference
env INK_STUDIO=/abs/path/ink-studio node kit/stills.cjs out/my-scene/scene.bin out/my-scene
```

Read the bake's size, counts, shape error and loop displacement. `verify.cjs`
compares the live scene and the decoded file in ink-studio. Inspect `reference.json`
and each `_differ.png`. Check row errors, runs and clusters on the subject before
judging the overall percentage. Scattered backdrop pixels are common. A coherent
missing edge can matter even when few pixels differ. Keep the reference views
for checking a [painter](references/painter.md) separately.

`still.png` is the fallback. Inspect `sheet.png` for six angles and `moments.png`
for eight moments. Watch the rendered sequence through a full loop and a turn,
checking occlusion, contact, popping and the final-to-first transition.

## Play or export

```sh
node player/serve.mjs out/my-scene/scene.bin out/my-scene/still.png 4173
```

Open `http://127.0.0.1:4173/` and stop the server after viewing. Alternatively,
the [browser check](references/proof.md) serves the scene, checks playback,
captures a screenshot and stops. Run these commands as needed.

```sh
node player/check.mjs out/my-scene/scene.bin out/my-scene/still.png out/my-scene/browser.png 4173
env INK_STUDIO=/abs/path/ink-studio node kit/gif.cjs out/my-scene/scene.bin out/my-scene/scene.gif
```

The [standalone player](references/hosting.md) cruises once every 30 seconds.
Check drag, flick, focused arrow keys and vertical page scroll on touch. Reduced
motion should hold the opening pose until input and stay at the chosen view.
Without WebGPU the still remains. The [kit GIF](references/gif.md) turns once
per loop at 15 fps (120 frames for 8 seconds) on an 864 × 576 stage rounded to
whole art pixels. Check the palette and seam on the actual export.
