---
name: vgpu-island
description: Build or troubleshoot WebGPU canvas islands with vgpu and WGSL in LiveView. Use for GPU artwork, state-driven shaders, device loss, blank canvases and rendering issues after patches.
---

# vgpu island

Keep the server-rendered picture visible until its replacement has actually drawn.
The page remains readable and usable without WebGPU, with reduced motion or after
device loss. Choose the rendering technique for the picture and let the shared
`platform/assets/js/canvas_island.ts` controller own its lifetime.

## Connect the island

- **HEEx** renders the hook root, still and canvas. Give the canvas or stage
  `phx-update="ignore"` and protect the hook's readiness flag on the root, e.g.
  `phx-mounted={JS.ignore_attributes(["data-gradient-ready"])}`. CSS reveals
  the canvas only for `[data-gradient-ready="true"]`. Absent means undecided,
  `"false"` means the still remains. Keep text outside the shader.
- **Hook** creates `createCanvasIsland(root, {}, kind)`. Map `mounted`,
  `disconnected`, `reconnected` and `destroyed` to `mount()`, `pause()`,
  `resume()` and `destroy()`. The controller handles visibility, intersection,
  frame scheduling, reduced motion, sizing and up to three device recoveries.
  Avoid a second frame loop or observers for the same work.
- **Kind** supplies `canvasSelector`, a dataset key such as `readyFlag: "gradientReady"`
  and `browserLoad` with a dynamic renderer import. Keep vgpu out of the initial
  bundle. Set `motionSensitive` for decorative movement and `continuous` only for
  autonomous movement. An interactive [splat scene](../splat-scenes-phoenix/SKILL.md)
  handles reduced motion itself to preserve manual control.
  For input or state changes, use `interact` to register listeners and
  cleanup. Apply current state with `onReady` for each new renderer. On a patch,
  pass changed `data-*` values to the renderer and call the interaction's `nudge()`.
  Use `onStrain` to hold continuous motion when frames fall behind.
- **Renderer** implements `IslandRenderer` with `resize(width, height)`,
  `step(snap)` returning whether anything moved, `present()`, `settled()` and
  `dispose()`. Use the controller's measured size. Its defaults are 1.5 DPR and
  1.5 million pixels, with an 8192-pixel side limit.

## vgpu 0.6

The template pins `vgpu` and `@vgpu/wgsl` together at `0.6.0` in
`platform/package.json`. Check the installed versions before using these APIs.
A typical single-pass setup uses the surface's real format for compilation.

```ts
import {prepareShader} from "@vgpu/wgsl/prepare"
import {effect, frame, init, surface} from "vgpu"

const gpu = await init()
let disposed = false
void gpu.lost.then(() => { if (!disposed) onDeviceLost() })
const stage = surface(gpu, canvas, {autoResize: false, alphaMode: "opaque", label: "name"})
stage.resize([size[0], size[1]])
const shader = effect(gpu, prepareShader(wgsl, "name.wgsl"), {label: "name.pass"})
await shader.compile(stage)
```

- Prepare WGSL once or use the build loader's static `.wgsl` import. Raw strings
  cause `VGPU-SHADER-SOURCE-UNPREPARED`. Set every uniform member with exact
  component counts on the first `shader.set(...)`. A surface is a render destination.
- Submit with `frame(gpu, f => f.pass(stage, shader))`. Frame callbacks are
  synchronous. Return `gpu.settled()` to include submitted work before revealing
  the canvas.
- Mark the renderer disposed before releasing the surface and device. Intentional
  disposal also resolves `gpu.lost`. Clean up on construction failure and rethrow.
  For many small pictures, `value_cards/shared_device.ts` shares one device.
  Release each effect and surface when leaving and the device on the last departure.

For version-specific APIs, run `npx vgpu docs ls`, `npx vgpu docs find effect` or
`npx vgpu docs cat /vgpu/surface.docs.md` from the installed project. Check
`/migrations/0.6.0.docs.md` for upgrades and `/guides/shipping-to-production.docs.md`
for release behavior. Online [docs](https://vgpu.sh/docs),
[agent guide](https://vgpu.sh/agents.md) and [index](https://vgpu.sh/llms.txt)
may describe a newer version.

Examples under `platform/assets/js/` include `feedback_lab.ts` with
`feedback_gradient.ts` for state changes, `hooks/theme_switch.ts` for on-demand
drawing at 3 DPR, `hooks/value_card.ts` for shared devices and the `crown`,
`world_cube`, `datascape`, `code_cube` and `holographic_card` hooks for artwork.

## Verify

Run `npm run typecheck` and the asset build in `platform/`. Check changed shaders
with `npx vgpu check <file>` and verify prepared artifacts are version 2 from
`@vgpu/wgsl/prepare-v2`. Watch the first frame replace the still and follow the
motion through input, a LiveView patch, tab hide and resume. Look for jumps,
idle rendering, overflow at 320 and 390 px, and `VGPU-*` errors. Verify the still
without WebGPU and check that both system and page motion settings stop autoplay.
State which rendering paths were actually observed.
