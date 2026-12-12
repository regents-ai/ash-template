---
name: animejs
description: Design, implement or debug Anime.js 5 motion in Phoenix LiveView, including hook lifecycles, transitions, gestures, SVG, timelines and animations interrupted by patches.
---

# Anime.js

Decide what the viewer should follow from one state to the next. A drawer should
stay attached to its edge, a count should land on the latest value, and a press
should feel immediate even when the server is slow. Ash owns the outcome and
LiveView owns the markup. Motion presents a change without delaying the action.

## Choose the smallest fit

For existing interactions, check `platform/assets/js/hooks/motion/`, `motion.ts`
and the examples at `/animations`. The [motion kit](references/liveview-islands.md)
often only needs markup such as `data-panel`, `data-cascade` or `phx-hook="MotionCount"`.
Use CSS or LiveView JS commands for simple transitions, and a scoped TypeScript hook
when the interaction needs coordination, interruption or continuous input.
[Choosing and troubleshooting](references/choosing-and-troubleshooting.md) covers
costs, WAAPI and motion that fails to play.

- Keep server content visible before JavaScript. Introduce newly arrived content
  without hiding and replaying HTML the reader has seen.
- For Regent interface transitions use transform and opacity, the existing layer
  and timing tokens, and no idle loops. Keep keyboard activation still. Honor
  reduced motion from either the OS or the page (`still(el)`) and preserve focus,
  readable costs, errors and outcomes.
- Animate the label (`<span data-press-label>`) inside a wallet button. Keep the
  hit area fixed and send every press independently, including rapid repeats.

## LiveView hooks

Use one `createScope({root: this.el})` per Anime.js hook. Create animations in the
scope constructor or its methods and call `scope.revert()` in `destroyed`. For moves
that return control to CSS, the kit's `play()` restores styles even on interruption.

Read `data-*` changes in `updated` or send a targeted `push_event` to `handleEvent`
and a scope method. Include the component DOM id and match it in the hook because
all listening hooks hear that event. Show success only after the action succeeds.

Patches can replace inline styles, split spans and layout IDs. Prefer a natural
resting state and server-rendered `data-layout-id`. Rebuild temporary DOM around
the patch or isolate browser-owned parts with `phx-update="ignore"` or
`JS.ignore_attributes`. Keep accessible text when splitting words.

## Version details

The template pins `animejs` to `5.0.0`. Check the app's pin and installed types
(`platform/node_modules/animejs/dist/modules/**/*.d.ts`). For an upgrade from 4.5,
use [moving to 5](references/moving-to-5.md), especially scroll sync and stagger
ranges. Some behavior changes compile cleanly.

- Pass `cubicBezier(...)` or `steps(4)` as imported functions. A string with
  arguments silently plays linear. In `createLayout` states use a name like
  `"outQuint"`. Change duration with `.stretch(ms)`.
- The newest animation on a property supersedes even a delayed child. Replaying,
  restarting or seeking the older animation can take it back. Loop boundaries
  also call child `onUpdate` with the start value.

Use the focused notes for [animation and easing](references/animation.md),
[timers and timelines](references/timer-timeline.md),
[dragging, animatables and scroll](references/interaction.md),
[scope, engine and stagger](references/scope-engine-utils.md),
[SVG, text and layout](references/svg-text-layout.md) or
[WAAPI and three.js](references/waapi-adapters.md). For exact docs, run
`uv run scripts/animejs_docs.py --list layout` in this skill and pass a matching
path such as `layout/layout-methods/record` instead of `--list layout`.

## Verify the interaction

Watch the rendered transition at normal speed, including the frames between
states. Interrupt it with another press, a reversal or a server patch. Check for
jumps, stale values, lost focus or residual styles after teardown. Verify the same
outcome with reduced motion and keyboard input. Run `npm run typecheck` in
`platform/` for TypeScript changes.
