---
name: splat-scenes-phoenix
description: Add a baked Gaussian splat scene to Phoenix LiveView or debug its WebGPU island, fallback stills, controls, GIF export, static delivery and embeddable page.
---

# Splat scenes on Phoenix

The reader should see the same composition from the first still through live
playback, even across a patch or reconnect. LiveView chooses the scene from the
URL. `SplatStage` renders the still and canvas, `SplatIsland` manages the browser
renderer and `SplatGif` exports the loop. Scene definitions are module data and
the files are static. This path needs no database, queue or server process per scene.

## Add a scene

For authoring, baking and comparison to the source, use [splat-scenes](../splat-scenes/SKILL.md).
The template's GIF button plays 160 frames at 50 ms each. Bake **8 seconds** with
at most **255 colours** to preserve speed and leave a palette entry for GIF encoding.

Use these paths relative to `platform/` in Ash Template.

1. Place the verified `RSPL` version 1 file unchanged at `priv/static/splats/<name>.bin`
   before compilation. Use the same lowercase, hyphenated name for its assets,
   URL and stage. Keep the editable scene source and its location for later bakes.
2. Add it to `SCENES` in `assets/js/splats/stills.mjs` and run `npm run stills:splats`
   with the project's Node version (`mise exec -- npm run stills:splats` where
   applicable). Check the wide, square, card and item pictures. This command
   regenerates the whole list, so review unrelated image changes.
3. Register an unnumbered tab in `SplatsLabLive` or a numbered entry with traits
   in `AshTemplateWeb.Scenes`. Describe the visible subject for screen readers.
   Check the tab URL, default choice and any card, preview or metadata links.

See [adding a scene](references/add-a-scene.md) for fields and image sizes,
[files](references/files.md) for source locations and [adoption](references/adopting.md)
for the components and build wiring in another app.

## Diagnose a mismatch

- **Stills disagree.** Compare `kit/format.cjs` with `assets/js/splats/studio/format.cjs`
  and the reader in `assets/js/splats/scene.ts`. In `painter.ts`, use the fog
  values only if `h.fogMax > 0 && h.fogStart < 1`. Otherwise emit zeros so an
  equal-edge `smoothstep` never reaches WGSL. Draw outlines only for `OUTLINE_EDGE > 0.0`.
- **Canvas disappears.** Protect `data-splats-ready` on the root and ignore patches
  to the canvas. Reveal the live layer once the first frame finishes. This
  [island](references/island.md) uses `motionSensitive: false` so reduced motion can
  keep interactive drawing while stopping autoplay. The [vgpu controller](../vgpu-island/SKILL.md)
  handles sizing and device loss.
- **Stale file or broken embed.** Use `Plug.Static` and `phx.digest` with gzip for
  `.bin` and digested asset paths for caching. Keep stable public preview URLs.
  Only the standalone session-free scene page permits arbitrary framing.
  Restrict cross-origin reads to public scene files and trait metadata. Preserve
  ordinary page policy. See [serving](references/serving.md).

## Check the result

Compare the site's still with the kit's reference. Watch the handoff and a full
loop on `/animations/splats?scene=<name>`. Inspect movement between frames, the
seam and layout stability on wide and phone screens. Change tabs, patch and
reconnect. Without WebGPU the still remains and unavailable controls stay hidden.
With reduced motion the view holds until input, then stays where released.

Exercise [controls and GIF export](references/controls.md) including drag, keys,
zoom, reset and download progress. Check the exported loop's duration and palette.
Use the [browser and serving checks](references/checks.md) for affected routes
and `make check` for template integration.
