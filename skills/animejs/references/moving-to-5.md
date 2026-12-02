# Moving to 5

Every change between animejs 4.5.0 and 5.0.0 that a Regent site can meet, and what to write
instead. Sources: the declarations and runtime of both installed versions, the
[migration guide](https://raw.githubusercontent.com/wiki/juliangarnier/anime/Migrating-from-v4-to-v5.md)
and the template's own move. Values marked **(measured)** were run on both versions in Node.

The template (`platform/package.json`) is on `"animejs": "5.0.0"`. Four template files show a
fix: `platform/assets/js/hooks/motion/moments.ts`, `platform/assets/js/hooks/frosted_glass.ts`,
`platform/assets/js/hooks/particle_lab.ts` and `platform/assets/js/wonders/fractal.ts`.

## Order

1. Pin `"animejs": "5.0.0"` exactly and install, so the lock file moves with it.
2. Fix the **Silent** changes first: nothing fails, the motion is just wrong.
3. Fix what **Throws**, then the **Types**, then read **Small**.
4. Run the [Check](#check) list, `npm run typecheck` in `platform/`, then the lab pages.

## Silent

### Ease strings

A string ease is either a plain name or one of the factory eases with arguments. Anything else
plays **linear, with no warning**. 4.5.0 already played the four function forms below as
linear, but logged a warning; 5.0.0 drops the warning.

The parser (`easings/eases/parser.js`) accepts arguments only on `in`, `out`, `inOut`, `outIn`
and the `Back` and `Elastic` eases. A misspelt name or arguments on any other name returns
linear.

| String | 5.0.0 at 25% of a 0 to 100 move **(measured)** | Write instead |
| --- | --- | --- |
| `"out(3)"`, `"inOut(2)"`, `"outIn(2)"` | Power curve (`out(3)` 57.813) | Keep |
| `"outBack(2)"`, `"outElastic(1, .55)"` | Parsed (85.938, 116.884) | Keep |
| `"outQuint"`, `"inOutSine"`, `"outExpo"`, `"linear"` | Parsed | Keep |
| `"cubicBezier(.5, 0, .5, 1)"` | 25.000, linear | `cubicBezier(.5, 0, .5, 1)` imported |
| `"steps(4)"` | 25.000, linear | `steps(4)` imported |
| `"linear(0, .5, 1)"` | 25.000, linear | `linear(0, .5, 1)` imported |
| `"irregular(10, 1)"` | 25.000, linear | `irregular(10, 1)` imported |
| `"outQuad(2)"` | 25.000, linear (4.5.0 threw a TypeError at render) | `"outQuad"` or `out(2)` |
| `"ouIn(5)"` (misspelt) | 25.000, linear | The right name |

`cubicBezier`, `steps`, `linear`, `irregular`, `spring` and the `eases` object import from
`"animejs"`. The imported `cubicBezier(.5, 0, .5, 1)` gives 10.589 at 25% and `steps(4)`
gives 25 at 30% **(measured)**.

In a `createLayout` state (`enterFrom`, `leaveTo`, `swapAt`), name the ease. The kit's list
leave moved from the string `"cubicBezier(0.23, 1, 0.32, 1)"`, which played linear, to
`"outQuint"` (`platform/assets/js/hooks/motion/moments.ts`).

Expo and Elastic curves moved by under 0.1% of the travel (expo now ends exactly on its
target). Every other named ease, the kit's three cubic-bezier curves and the template's 16
spring settings give the same values and durations.

### Scroll sync

A number `sync` on `onScroll()` is on a new scale. It smooths less near `1` and more near `0`,
and catches up in the same time at any frame rate. To keep the 4.5.0 catch-up time at 60 fps:

```js
const sync5 = Math.log(-150 * Math.log(.99 - .19 * sync4)) / Math.log(227)
```

| 4.5.0 | 5.0.0 |
| --- | --- |
| `.1` | `.27` |
| `.12` | `.3` |
| `.25` | `.4` |
| `.5` | `.52` |
| `.75` | `.59` |
| `.9` | `.63` |
| `.99` | `.65` |

At `.99` 4.5.0 caught up in about 0.4 s at 60 fps; 5.0.0 takes about 0.07 s. At `.1` 4.5.0
took about 3 s; 5.0.0 takes about 8 s. The runtime damps with `.004 * 227 ** sync` against
the time since the last scroll event (`events/scroll.js`), so a value left unconverted lags far
more near `0` and far less near `1`. The frosted glass moved from `0.12` to `0.3`
(`platform/assets/js/hooks/frosted_glass.ts`).

### Composition

The newest animation on a property wins outright, including over an older animation's child
still in its `delay`. 4.5.0 let the older delayed one win.

```js
animate(el, {x: 200, delay: 200})
animate(el, {x: 300})
// 4.5.0 ended at 200; 5.0.0 ends at 300 (measured)
```

- A reused object needs no cancel: an object animated again while its earlier timeline still
  has delayed children on the same property behaves like a fresh one.
- Only `.restart()`, `.play()` or `.seek()` on the replaced animation takes its properties
  back. The newer one is then cancelled without its `onComplete`.
- A replaced animation seeked to a time before the newer one was created no longer writes the
  property it lost.
- Three template glitches end with no code change: the segmented control's indicator reversing
  inside its trail (`hooks/motion/travel.ts`), the twin cube's second label staying shown after
  a quick hover out (`hooks/twin_cube.ts`), and a reused ink drop thinning early
  (`wonders/ink.ts`).

An Animatable is the exception to "nothing to do". It animates from its own last number, not
the object's current value, and a duration or ease passed to a call stays for later calls
(both versions). After a timeline moved the same value, 5.0.0 lets the hand-follow win, but it
jumps from its stale number. Hand over first with a zero-duration call and pass the duration
on every later call:

```ts
turn.yaw!(state.yaw, 0)       // take over from where the timeline left it
turn.yaw!(target, TURN)       // then follow, duration on every call
```

`platform/assets/js/wonders/fractal.ts` does this when a drag starts after a tour.

### Timeline children

- **`from` values apply at add.** A child writes its `from` value when it is added, when no
  earlier child animates the same property, with no callbacks. 4.5.0 wrote it on the first tick
  or on `.init()` **(measured: `{a: 0, b: 50}` against `{a: 1, b: 0}`)**. Drop `.init()` calls
  made only for this; read nothing from the targets between `.add()` and play expecting the old
  values.
- **The loop turn.** When a `loop: true` timeline wraps, every child goes back to its start and
  its `onUpdate` fires with its `from` value, after the callbacks placed at the turn. An
  `onUpdate` that writes shared state checks that it is its child's turn
  (`platform/assets/js/hooks/particle_lab.ts`).
- **A child with `delay`** takes the property from earlier children when its own animation
  starts, after the delay, and the earlier children keep playing meanwhile. It gives the same
  values as the same child placed at the end of its delay. A child with `reversed: true` or a
  `playbackEase` still takes the property at its position, except a property with a `from`
  value. `svg.morphTo()` and `scrambleText()` in a delayed child start from the shape or text at
  the end of the delay.
- **A range as a position** starts at its first value: after the timeline end with no `start`,
  or after a label or relative `start`. `stagger([100, 300])` after a 1000 ms child placed three
  children at 1100, 1200, 1300 **(measured)**. Keep 4.5.0 timing with `stagger([0, 200])`.
- **Floating point noise** can show in child values (`29.999899999999997`). Round with
  `modifier: utils.round(4)`.

### Values

- **Stagger range `start`** adds to both ends: `stagger([200, 800], {start: 100})` gives 300,
  600, 900 (4.5.0: 100, 400, 700) **(measured)**. Keep the 4.5.0 values with
  `stagger([0, 600], {start: 100})`.
- **`utils.get()` colours** read `'rgba(255,0,0,1)'` (4.5.0: `'#ff0000'`) **(measured)**. Read
  channels with `utils.parseColor()`, which returns `[r, g, b, a]` for hex, `rgb()`, `hsl()`,
  `oklab()`, `oklch()` and `color()`; other strings, such as `'red'`, give `[0, 0, 0, 1]`
  **(measured)**.
- **`.then()`** resolves with its callback's result, waits for a returned promise or
  animation, rejects when the callback throws, and resolves to the instance with no callback
  **(measured)**. 4.5.0 resolved `undefined` and never settled on a throw. It still never
  settles after `cancel()` or on a `muted` instance.
- **Transforms**: an individual transform (`x`, `rotate`) wins over `transform` in the same
  animation whatever the order; `transform` is written after the other animated styles, which
  reorders the `style` attribute and `MutationObserver` records.
- **`muted`** is now a parameter: it keeps the timing and writes nothing, calls nothing and never
  resolves `.then()`. A target property named `muted` can no longer be animated or set with
  `utils.set()`; write `video.muted = true`.
- **Function-based `delay`** runs before the function-based `to`, `from`, `ease` and
  `duration` of the same property (**measured**: `["delay", "to"]`, 4.5.0 `["to", "delay"]`).
  Functions sharing a counter or seeded random give other results. A function value that
  returns its own `delay` (`scrambleText()`) still runs the `delay` function.
- **A custom ease function** runs once per frame for every property and target that share its
  ease, delay and duration. A counter or random inside it sees fewer calls.
- **`irregular()`** gives each step a random speed around a constant pace; it no longer holds
  still or reaches `1` early. Pass a seed for the same steps every call: `irregular(12, 1.5, 7)`.
- **`reversed: true` with `loopDelay`** holds the start of the next loop during each loop delay
  and calls `onLoop` when the delay starts.
- **A negative `delay` on a looped animation**, once seeked, shows the seeked time.
- **Draggable velocity** under `engine.timeUnit = 's'` reads pixels per second, and
  `minVelocity` / `maxVelocity` are in pixels per second (`maxVelocity` default 50000).
  Under the default `'ms'` they stay pixels per millisecond (default 50).
- **`engine.deltaTime` and `utils.damp()`** under `timeUnit = 's'` read and take the unit
  (0.0167 at 60 fps). Remove the conversions added for 4.5.0.
- **Three.js `visible`**: a scale or opacity above 0 shows a mesh only when a scale or opacity
  of 0 hid it, and `utils.get(mesh, 'visible')` reads `true` for a mesh hidden that way. A mesh
  set `visible = false` stays hidden under `animate(mesh, {scale: [1, 2]})`; 4.5.0 showed it.

## Throws

Each assignment throws a `TypeError` in a module **(measured)**:

| Assignment | Write instead |
| --- | --- |
| `animation.duration = 2000`, also on timers and timelines | `animation.stretch(2000)` |
| `iterationDuration = ...` | `stretch()` on the whole, or add a child to a timeline |
| `waapiAnimation.duration = ...` | Create it with the duration |
| `spring.settlingDuration = ...` | `spring.stretch(ms)`; refused at or below `minSettlingDuration` |
| `deltaTime = ...` on the engine, timers, animations, timelines | Read it only |
| `draggable.velocity = ...` | Read it only |

`computeDeltaTime()` is gone from the engine, timers, animations and timelines: read
`deltaTime`. `timeline.labels` has no prototype, so `tl.labels.hasOwnProperty('intro')`
throws; write `Object.hasOwn(tl.labels, 'intro')`.

## Types

- `RandomNumberGenerator` is removed: `ReturnType<typeof utils.createSeededRandom>`.
- `utils.forEachChildren(parent, cb, reverse?)`, `addChild(parent, child, sortMethod?)` and
  `removeChild(parent, child)` take no link names; items are always linked by `_prev` and
  `_next`, and extra names are ignored.
- `.then` is a getter typed
  `<T>(callback?: (this: void, self: Omit<this, 'then'>) => T) => Promise<Awaited<T>>`.
- `Callback<T, This = T>`; a spring's `onComplete` is `Callback<JSAnimation, Spring>`.
- Layout `onComplete` and `onPause` are `Callback<Timeline, void>`; `LayoutAnimationParams` omits
  `muted`.
- `revert(render?: boolean)` on timers, animations and timelines; `render: false` skips the seek
  to 0. `Timeline.reset(softReset?)`.
- `tl.sync()` also takes `{target, id?, muted?}` and `tl.call()` also takes
  `{callback, id?, muted?}`.
- `utils.random()` also takes `{min?, max?, decimals?, seed?, perTarget?}`; `perTarget: true`
  returns a generator. `randomPick()` and `shuffle()` take any `(min, max) => number`.
- `irregular(length?, randomness?, seed?: number | false)`.
- `engine.reqId` is `number | NodeJS.Timeout` (was `NodeJS.Immediate`).
- The three.js `threeAdapter` declaration is complete; `TargetAdapterEntry.set` gets the tween.
- `version` is exported (`'5.0.0'`).

## Small

- A zero duration reads `1e-7` (4.5.0: `1e-11`) **(measured)**.
- Times and stagger values round to 7 decimals: `stagger(1 / 3)` gives `0.3333333`, and
  `stagger(1e-8)` gives 0.
- `currentTime` and `iterationCurrentTime` read whole milliseconds in the time unit:
  `seek(12.123456789)` reads `12` under `'ms'` and `seek(.12345678)` reads `0.123` under `'s'`
  (4.5.0: `12.1235`, `0.1235`) **(measured)**. The guide says 7 decimals; the runtime disagrees.
- `'<'` on an empty timeline starts at 0 (4.5.0 threw a `TypeError`) **(measured)**.
- An unknown label in a position resolves to the timeline end: `'nope+=100'` after a 100 ms
  child places the next one at 200 **(measured)**.
- `engine.pause()` is a hard freeze: an animation created while the engine is paused schedules
  no frame **(measured)**; 4.5.0 started ticking again. `pause()` and `resume()` return the
  engine.
- A spring has a read-only `minSettlingDuration` and `stretch(ms)`; `spring({bounce: .2,
  duration: 300}).stretch(1000)` settles at 980, not exactly 1000 **(measured)**.
- `ScrollObserver.refreshDebug()` is new and `debug()` returns the observer.
- The library is larger. `animate`, `createScope` and `stagger` together go from 14.9 to
  16.9 KiB gzip, with `createTimeline` from 15.9 to 19.9 and with `createLayout` from 23.4 to
  28.5 **(measured)**. Read the site's `app.js` size after the move; the table is in
  [choosing-and-troubleshooting.md](choosing-and-troubleshooting.md#cost).
- A layout entrance leaves the new element's `style` attribute clean. 4.5.0 left
  `translate: none` on it after a `transform` string in `enterFrom` **(measured in headless
  Chromium)**.
- `timeline.revert()` restores every child's values; it still does not call a synced
  object's own `revert()`.
- Reusing a label name moves the label (`labels.a` reads the newer time) **(measured)**.

## Clock

5.0.0 reads `performance.now()` and the frame timestamp; 4.5.0 read `Date.now()`. Outside a
browser the engine ticks with `setTimeout` (was `setImmediate`) and starts un-paused.

- A test that fakes time fakes `performance.now`.
- With `engine.useDefaultMainLoop = false`, creating an animation no longer brings the engine
  clock up to date (`timer/timer.js`: "Skip it with useDefaultMainLoop off"; 4.5.0 called
  `engine.requestTick(now())` whenever no frame was scheduled). A hand-ticked test calls
  `engine.update()` right before creating an animation after any stretch where the clock moved
  without an update, or the new animation is placed from a stale time and an older one can
  wrongly win. The browser's own loop is not affected.
- `engine.update(time?)` takes a `performance.now()` timestamp.
- A `loop: true` timeline whose very first frame comes after a stall longer than the loop
  turns before it lands; 4.5.0 played that frame as one pass with no turn. After a turn
  inside one frame only the `call()` callbacks before the landing time run again, not a
  finished child's `onUpdate`, so state written from `onUpdate` differs between the two
  **(measured)**. With one frame played before the stall both versions land alike. A frozen
  test clock produces this: in Playwright every page after the first in one browser context
  arrives frozen once `clock.pauseAt()` was called, so play a frame before jumping the clock.

## Check

Run from the folder holding the site's `package.json` (`platform/` or `platform/assets/`).
On macOS, `git grep` needs `-P`. Each search lists lines to read, not lines that are wrong.

```bash
js=(-- '*.ts' '*.tsx' '*.js')
grep -n '"animejs"' package.json                                                  # pin reads "5.0.0"
git grep -nP "ease:\s*['\"](cubicBezier|steps|linear|irregular)\(" "${js[@]}"    # ease strings
git grep -nP "['\"](in|out|inOut|outIn)(Quad|Cubic|Quart|Quint|Sine|Expo|Circ|Bounce)\(" "${js[@]}"
git grep -nP "sync:[^,}]*\d*\.\d" "${js[@]}"                                     # scroll sync scale
git grep -nP "\.(duration|iterationDuration|settlingDuration|deltaTime|velocity)\s*=[^=]" "${js[@]}"
git grep -nP "computeDeltaTime|labels\.(hasOwnProperty|toString)" "${js[@]}"
git grep -nP "stagger\(\[[^\]]+\],\s*\{[^}]*start" "${js[@]}"                     # range start
git grep -nP "\.add\([^)]*stagger\(\[" "${js[@]}"                                 # range as position
git grep -nP "utils\.get\([^)]*(color|Color|fill|stroke)" "${js[@]}"              # colour reads
git grep -nP "\.then\(" "${js[@]}"                                                # then results
git grep -nP "transform:\s*['\"\x60]" "${js[@]}"                                  # transform with x or rotate
git grep -nP "\bmuted:" "${js[@]}"                                                # muted property
git grep -nP "delay:\s*\(" "${js[@]}"                                             # function delay order
git grep -nP "loop:\s*(true|[0-9])" "${js[@]}"                                    # loop turn onUpdate
git grep -nP "\.init\(\)" "${js[@]}"                                              # init for from values
git grep -n createAnimatable "${js[@]}"                                           # hand-over after a timeline
git grep -nP "(forEachChildren|addChild|removeChild)\(" "${js[@]}"                # link names
git grep -nP "RandomNumberGenerator|timeUnit|Date\.now|useDefaultMainLoop" "${js[@]}"
```

A spring's `bounce`, `duration`, `stiffness`, `damping`, `mass` and `velocity` setters remain,
so `spring(...).velocity = ...` is fine. Read only the Anime.js results of the `.then(` search.

Then `npm run typecheck`, and open the site's motion pages in a browser. On the template
lab: `/animations/frosted-glass` (scroll), `/animations/particles` (loop turn),
`/animations/wonders` (drag after a tour), `/animations/parts` (segmented control),
`/animations/twin-cube` and `/animations/ink` (reuse), and any page with a kit list that
removes rows (list leave).
