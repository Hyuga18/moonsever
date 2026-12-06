> **Superseded 2026-12-07:** Moonsever pivoted from browser Three.js + Rapier to a full downloadable desktop 3D game in **Godot 4** (GDScript, built-in Jolt Physics, Forward+, GUT). See [2026-12-07-first-night-v0.1-godot.md](2026-12-07-first-night-v0.1-godot.md) for the active v0.1 plan. Kept for history.

# Moonsever v0.1 "First Night" Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A gray-box browser slice where Tōya fights Husks and Wailers across one field with Ember and Moonlight and beats the Matron's phases 1–2, at 60 fps, to prove the combat is fun.

**Architecture:** Plain three.js scene with a fixed-step game loop and Rapier physics. Gameplay rules (stats, timing windows, targeting, reactions, AI states, boss phases, night timer, key bindings) live in pure TypeScript modules with Vitest tests. Thin "view" modules wire them to three.js, Rapier and the DOM. All tunable numbers live in one file, `src/tuning.ts`.

**Tech Stack:** Vite, TypeScript (strict), three, @dimforge/rapier3d-compat, Vitest.

**Spec:** `docs/design.md` (sections "First playable", "Controls and camera", "Combat", "Blights", "First region").

## Global Constraints

- Original IP only: no names, looks or techniques from existing anime or games.
- Keyboard and mouse only; Chrome desktop; steady 60 fps on a laptop.
- Every gameplay key goes through the action layer (`src/input/`). No module reads `KeyboardEvent.code` directly except `src/input/input.ts`.
- Default bindings exactly as in the design doc's Controls table.
- Gray boxes only (three primitives); no external art assets in v0.1.
- Version `0.1.0` in `package.json`.
- Git: Meinard commits. Every "Checkpoint" step means stop and report so he can commit; agents never run `git commit`, create branches or push.
- Skills during execution: `ponytail` (full), `test-driven-development`, `threejs-fundamentals`, `threejs-interaction`, `threejs-lighting`, `threejs-geometry`; for the HUD and Controls screen: `design-taste-frontend` → `ui-ux-pro-max` → `apple-design` → `impeccable`.

## Tuning values (my calls, all in `src/tuning.ts`)

The spec has no numbers yet. These are starting values to tune by playing.

```ts
export const T = {
  player: { hp: 100, walk: 6, jumpVel: 7, gravity: -24, dodgeTime: 0.35, dodgeIframes: 0.25, dodgeDist: 5,
            perfectDodgeWindow: 0.15, slowmoScale: 0.5, slowmoTime: 1.0 },
  spirit: { max: 100, start: 50, perHit: 4, resonanceRefund: 10 },
  resonance: { windowStart: 0.7, windowLen: 0.12, mult: 2 },   // fraction of swing time; seconds; damage ×
  ember: { f1: { dmg: 10, swing: 0.35, range: 2.5, arcDeg: 100, hits: 3, markTime: 4 },
           f2: { minCharge: 0.3, maxCharge: 1.2, dmgMin: 25, dmgMax: 50, speed: 20, radius: 3, cost: 20, cd: 2 },
           f3: { dist: 8, time: 0.25, trailTime: 3, trailDps: 5, cost: 15, cd: 1.5 } },
  moon:  { f1: { dmg: 9, swing: 0.3, range: 2.5, arcDeg: 90, hits: 2, waveLen: 12, waveDmg: 8 },
           guard: { parryWindow: 0.2, reflectMult: 1.5, staggerTime: 1, blockReduce: 0.5, blockCost: 5 },
           f3: { dist: 6, cost: 15, cd: 1.5 } },
  eclipse: { mult: 2 },
  switchCd: 0.2,
  lantern: { radius: 8, inLightMult: 1.25, flareRadius: 6, flarePush: 8, blindTime: 2, flareCharges: 3 },
  husk: { hp: 40, speed: 3, grabRange: 1.5, grabTime: 1.5, grabDmg: 15 },
  wailer: { hp: 30, keepMin: 10, keepMax: 14, castTime: 1.2, shotDmg: 10, shotSpeed: 12, cd: 3 },
  matron: { masks: 6, maskHp: 40, openAt: 4, hearthHp: 300, lanterns: 3, lanternDps: 10, swipeDmg: 20,
            cryShots: 5, pullTime: 2, summonHusks: 3, summonCd: 15 },
  nests: { count: 3, husks: 4, wailers: 2, wakeDist: 25 },
  night: { length: 600, bossWakeAt: 420 },                       // seconds
  loop: { step: 1 / 60, maxSubsteps: 5 },
} as const;
```

**Decisions of mine for gaps in the spec (flag any you disagree with):**
- **Eclipse in v0.1:** a Moonlight hit (or a reflected shot) on a target carrying an Ember mark consumes the mark and deals ×2.
- **Dawn during the boss fight:** the night timer freezes while the Matron is awake ("Last Light"). Dying is the only way to lose.
- **Ties:** if the boss and Tōya die on the same tick, the player wins.
- **Enemy pathing:** direct steering, no navmesh. The v0.1 field is open (ponytail: add recast-navigation when region layouts need it).
- **Matron v0.1 ends after phase 2:** when the hearth breaks, show "Dawn breaks — to be continued (Phase 3)".

## Review Focus

1. **Window blur or pointer-lock loss while holding keys:** no stuck movement or charging. All held actions release on `blur`/`pointerlockchange`. Test in Task 2.
2. **A long frame (tab hidden, then back):** the loop clamps to `maxSubsteps`, so nothing tunnels or explodes. Test in Task 1.
3. **Corrupted or old saved bindings in localStorage:** fall back to the defaults, keep any valid entries, and never crash. Test in Task 2.
4. **Not enough Spirit for a Form:** the Form doesn't fire, Spirit never goes negative, and the HUD flashes the bar. Test in Task 4.
5. **Rebinding to Esc, or to a key another action uses:** Esc is reserved (pause); a conflict asks to swap or cancel and never leaves two actions on one key. Test in Task 2.

---

## File Structure

```
index.html                    canvas + HUD root
src/main.ts                   boot: physics init, scene, systems wiring
src/tuning.ts                 all numbers above
src/core/loop.ts              fixed-step accumulator (pure) + rAF driver
src/core/rng.ts               mulberry32 seeded RNG
src/input/actions.ts          Action type + DEFAULT_BINDINGS
src/input/bindings.ts         pure: rebind, conflicts, load/save
src/input/input.ts            DOM → action state (pressed/held/released)
src/ui/controls-menu.ts       Controls screen (rebinding)
src/ui/hud.ts                 HP, Spirit, Style, cooldowns, flare charges, boss bar, end screen
src/world/scene.ts            renderer, camera, fog, sky, dusk→dawn lighting
src/world/field.ts            terrain, instanced grass, ruin island, boss square
src/world/breakables.ts       pre-split props → dynamic debris on hit
src/player/player.ts          Rapier character controller, jump, dodge, Form-3 moves
src/player/camera.ts          third-person orbit + lock-on framing
src/combat/stats.ts           pure: health, spirit, damage, resonance, dodge windows
src/combat/targeting.ts       pure: inArc, softTarget
src/combat/styles.ts          Style/Form data from tuning
src/combat/forms.ts           runs Forms: melee arcs, projectiles, trails, guard
src/combat/reactions.ts       pure: Ember mark + Eclipse
src/lantern/lantern.ts        pure light rules + view (point light, flare)
src/enemies/ai.ts             pure FSMs for Husk and Wailer
src/enemies/enemies.ts        spawn, steering, nests, view
src/boss/matron.ts            pure phase machine + view
src/run/night.ts              pure timer, phases, win/lose
tests/*.test.ts               one file per pure module
```

---

### Task 1: Scaffold, scene and fixed-step loop

**Files:**
- Create: `package.json`, `tsconfig.json`, `vite.config.ts`, `index.html`, `src/main.ts`, `src/tuning.ts`, `src/core/loop.ts`, `src/core/rng.ts`, `src/world/scene.ts`
- Test: `tests/loop.test.ts`, `tests/rng.test.ts`

**Interfaces:**
- Produces: `stepsFor(acc: number, dt: number): { steps: number; acc: number }` (uses `T.loop`); `startLoop(update: (dt: number) => void, render: (alpha: number) => void): () => void`; `rng(seed: number): () => number`; `createScene(canvas: HTMLCanvasElement): { renderer, scene, camera, setNightTime(t01: number): void }`.

- [ ] **Step 1: Set up** `package.json` (`"version": "0.1.0"`, scripts `dev`, `build` = `tsc --noEmit && vite build`, `test` = `vitest run`), install `three @dimforge/rapier3d-compat` and dev deps `vite typescript @types/three vitest`. (Needs Meinard's OK; npm installs were blocked by auto mode earlier.)
- [ ] **Step 2: Write failing tests**
```ts
test('stepsFor accumulates', () => expect(stepsFor(0, 1/30)).toEqual({ steps: 2, acc: expect.closeTo(0, 6) }));
test('stepsFor clamps long frames', () => expect(stepsFor(0, 5).steps).toBe(5));
test('stepsFor drops excess after clamp', () => expect(stepsFor(0, 5).acc).toBeLessThan(1/60));
test('rng is deterministic', () => { const a = rng(42), b = rng(42); expect([a(),a()]).toEqual([b(),b()]); });
test('rng in [0,1)', () => { const r = rng(1); for (let i=0;i<1000;i++){ const v=r(); expect(v).toBeGreaterThanOrEqual(0); expect(v).toBeLessThan(1);} });
```
- [ ] **Step 3: Run** `npx vitest run tests/loop.test.ts tests/rng.test.ts`. Expected: FAIL (not defined).
- [ ] **Step 4: Implement** `loop.ts`, `rng.ts` (mulberry32), and `scene.ts` (ACESFilmic, exponential fog, hemisphere + directional moon light; `setNightTime` lerps dusk orange → night blue → dawn pale gold for sky, fog and light colors).
- [ ] **Step 5: Run tests.** Expected: PASS. `npm run dev` shows a lit ground plane and the sky changing when `setNightTime` is driven from 0→1 in a debug loop.
- [ ] **Step 6: Checkpoint** (Meinard commits).

### Task 2: Actions, rebindable bindings and DOM input

**Files:**
- Create: `src/input/actions.ts`, `src/input/bindings.ts`, `src/input/input.ts`
- Test: `tests/bindings.test.ts`, `tests/input.test.ts`

**Interfaces:**
- Produces: `type Action = 'moveF'|'moveB'|'moveL'|'moveR'|'jump'|'dodge'|'form1'|'form2'|'form3'|'switchStyle'|'flare'|'realm'|'lockOn'|'interact'|'map'|'pause'`; `DEFAULT_BINDINGS: Record<Action, string[]>` (codes like `'KeyW'`, `'Mouse0'`, `'Mouse1'`, `'Mouse2'`, `'Tab'`; `lockOn: ['Mouse1','Tab']`, where Mouse1 is the middle button); `rebind(b, action, code): { bindings } | { conflict: Action }`; `swap(b, action, code, other): Bindings`; `loadBindings(raw: string | null): Bindings`; `saveBindings(b): string`; `class Input { held(a): boolean; pressed(a): boolean; released(a): boolean; mouseDelta(): {x,y}; endFrame(): void; releaseAll(): void }`.

- [ ] **Step 1: Write failing tests**
```ts
test('defaults match design', () => { expect(DEFAULT_BINDINGS.form3).toEqual(['KeyE']); expect(DEFAULT_BINDINGS.form1).toEqual(['Mouse0']); });
test('rebind free key', () => expect(rebind(DEFAULT_BINDINGS,'flare','KeyG')).toEqual({ bindings: expect.objectContaining({ flare: ['KeyG'] }) }));
test('rebind conflict reported', () => expect(rebind(DEFAULT_BINDINGS,'flare','KeyQ')).toEqual({ conflict: 'switchStyle' }));
test('swap leaves no shared key', () => { const b = swap(DEFAULT_BINDINGS,'flare','KeyQ','switchStyle'); expect(b.flare).toEqual(['KeyQ']); expect(b.switchStyle).toEqual(['KeyR']); });
test('Escape is reserved', () => expect(() => rebind(DEFAULT_BINDINGS,'jump','Escape')).toThrow());
test('corrupt storage → defaults', () => expect(loadBindings('{nope')).toEqual(DEFAULT_BINDINGS));
test('partial storage keeps valid entries', () => expect(loadBindings(JSON.stringify({ jump:['KeyJ'], bogus:['KeyZ'] })).jump).toEqual(['KeyJ']));
test('round trip', () => expect(loadBindings(saveBindings(DEFAULT_BINDINGS))).toEqual(DEFAULT_BINDINGS));
test('releaseAll clears held', () => { const i = new Input(new EventTarget(), DEFAULT_BINDINGS); i.onDown('KeyW'); i.releaseAll(); expect(i.held('moveF')).toBe(false); });
```
- [ ] **Step 2: Run** `npx vitest run tests/bindings.test.ts tests/input.test.ts`. Expected: FAIL.
- [ ] **Step 3: Implement.** `Input` takes a target and the bindings, exposes `onDown(code)`/`onUp(code)` for tests, and listens to keydown/keyup/mousedown/mouseup/mousemove, `blur` and `pointerlockchange` (→ `releaseAll`). It calls `preventDefault` on Tab and on bound keys only. Storage key `moonsever.bindings.v1`.
- [ ] **Step 4: Run tests.** Expected: PASS.
- [ ] **Step 5: Checkpoint.**

### Task 3: Controls screen

**Files:**
- Create: `src/ui/controls-menu.ts`; Modify: `index.html`, `src/main.ts`

**Interfaces:**
- Consumes: Task 2 `rebind`, `swap`, `saveBindings`, `DEFAULT_BINDINGS`.
- Produces: `openControlsMenu(bindings, onChange: (b) => void): void`, opened from the pause menu (Esc).

- [ ] **Step 1: Build** the list of actions with their current keys (shown as labels like "Left click", "E"). Click "Rebind", then press a key or mouse button (Esc cancels). On conflict show "Q is used by Switch Style — Swap / Cancel". Add "Reset to defaults". Save on every change. Keyboard-accessible, with visible focus.
- [ ] **Step 2: Verify manually:** rebind Flare to G, reload the page, and G still triggers Flare; rebind Flare to Q and choose Swap, and Switch Style is now R; Reset works.
- [ ] **Step 3: Checkpoint.**

### Task 4: Combat core rules

**Files:**
- Create: `src/combat/stats.ts`, `src/combat/targeting.ts`, `src/combat/reactions.ts`
- Test: `tests/stats.test.ts`, `tests/targeting.test.ts`, `tests/reactions.test.ts`

**Interfaces:**
- Produces: `type Fighter = { hp: number; maxHp: number; spirit: number }`; `spend(f, cost): boolean` (false and unchanged if short); `gainSpirit(f, n)` (capped at max); `damage(f, amount): { dead: boolean }`; `isResonance(tSinceSwingStart: number, swing: number): boolean`; `isPerfectDodge(tSinceDodgeStart: number): boolean`; `inArc(origin: V2, facing: V2, target: V2, range: number, arcDeg: number): boolean`; `softTarget(origin, facing, targets: {id: number; pos: V2}[], range: number): number | null` (nearest inside a 120° cone); `type Marks = Map<number, number>` (enemyId → expiry time); `applyEmberMark(m, id, now)`; `eclipse(m, id, now, baseDmg): number` (×2 and consumes the mark if active).

- [ ] **Step 1: Write failing tests**
```ts
test('spend refuses when short', () => { const f = { hp:100, maxHp:100, spirit:10 }; expect(spend(f,20)).toBe(false); expect(f.spirit).toBe(10); });
test('spirit capped', () => { const f = { hp:1, maxHp:1, spirit:98 }; gainSpirit(f,10); expect(f.spirit).toBe(100); });
test('damage kills at 0', () => expect(damage({ hp:5, maxHp:5, spirit:0 }, 5).dead).toBe(true));
test('resonance window', () => { expect(isResonance(0.35*0.7+0.01, 0.35)).toBe(true); expect(isResonance(0.35*0.7-0.01, 0.35)).toBe(false); expect(isResonance(0.35*0.7+0.13, 0.35)).toBe(false); });
test('perfect dodge window', () => { expect(isPerfectDodge(0.1)).toBe(true); expect(isPerfectDodge(0.2)).toBe(false); });
test('inArc', () => { expect(inArc({x:0,y:0},{x:0,y:1},{x:0,y:2},2.5,100)).toBe(true); expect(inArc({x:0,y:0},{x:0,y:1},{x:0,y:-2},2.5,100)).toBe(false); });
test('softTarget picks nearest in cone', () => expect(softTarget({x:0,y:0},{x:0,y:1},[{id:1,pos:{x:0,y:5}},{id:2,pos:{x:0,y:3}},{id:3,pos:{x:0,y:-1}}],10)).toBe(2));
test('eclipse doubles and consumes', () => { const m: Marks = new Map(); applyEmberMark(m,7,0); expect(eclipse(m,7,1,9)).toBe(18); expect(eclipse(m,7,1,9)).toBe(9); });
test('expired mark no bonus', () => { const m: Marks = new Map(); applyEmberMark(m,7,0); expect(eclipse(m,7,5,9)).toBe(9); });
```
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** with values from `T`. **Step 4: Run** → PASS. **Step 5: Checkpoint.**

### Task 5: Player controller and camera

**Files:**
- Create: `src/player/player.ts`, `src/player/camera.ts`; Modify: `src/main.ts`

**Interfaces:**
- Consumes: `Input` (Task 2), `isPerfectDodge` (Task 4), Rapier world from `main.ts`.
- Produces: `class Player { pos: THREE.Vector3; facing: THREE.Vector2; fighter: Fighter; dodgeStart: number | null; invulnerable(now): boolean; dashTo(dir: V2, dist: number, time: number): void; blinkTo(dir: V2, dist: number): void; update(dt, input, camYaw): void }`; `class CameraRig { yaw: number; lockTarget: THREE.Object3D | null; update(dt, playerPos, input): void }`.

- [ ] **Step 1: Implement** the capsule Rapier `KinematicCharacterController` (walk, jump, gravity from `T.player`), a dodge (Shift: `dodgeDist` over `dodgeTime`, i-frames for `dodgeIframes`), and `dashTo`/`blinkTo` for Form 3 (blink ignores enemy collision). The camera is a pointer-locked third-person orbit over the shoulder. Lock-on (MMB/Tab) frames the player and the target, and pulls back 2× for the Matron.
- [ ] **Step 2: Verify manually:** walk/jump/dodge on the plane, lock-on toggles, the camera never clips into the ground, and alt-tab releases movement.
- [ ] **Step 3: Checkpoint.**

### Task 6: Styles, Forms and the guard

**Files:**
- Create: `src/combat/styles.ts`, `src/combat/forms.ts`; Modify: `src/main.ts`
- Test: `tests/forms.test.ts`

**Interfaces:**
- Consumes: Tasks 4 and 5.
- Produces: `type StyleId = 'ember' | 'moon'`; `class Arsenal { active: StyleId; carried: [StyleId, StyleId]; switch(now): boolean; cooldownLeft(form: 1|2|3, now): number; tryForm(form: 1|2|3, now, fighter): boolean }` (pure: cooldown + Spirit gate); `class FormRunner { update(dt, now, input, player, targets): HitEvent[] }` with `type HitEvent = { targetId: number; dmg: number; resonance: boolean; element: 'ember'|'moon'; reflected?: boolean }`; `guardResult(tSincePress: number): 'parry' | 'block'`.

- [ ] **Step 1: Write failing tests**
```ts
test('form gated by spirit', () => { const a = new Arsenal(); const f = { hp:100,maxHp:100,spirit:10 }; expect(a.tryForm(2,0,f)).toBe(false); expect(f.spirit).toBe(10); });
test('form cooldown', () => { const a = new Arsenal(); const f = { hp:100,maxHp:100,spirit:100 }; expect(a.tryForm(3,0,f)).toBe(true); expect(a.tryForm(3,1,f)).toBe(false); expect(a.tryForm(3,1.6,f)).toBe(true); });
test('switch cooldown', () => { const a = new Arsenal(); expect(a.switch(0)).toBe(true); expect(a.active).toBe('moon'); expect(a.switch(0.1)).toBe(false); });
test('guard parry window', () => { expect(guardResult(0.1)).toBe('parry'); expect(guardResult(0.3)).toBe('block'); });
```
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** `Arsenal` and `guardResult`. Then `FormRunner`:
  - **Ember F1:** a 3-hit combo of `inArc` checks; applies the Ember mark.
  - **Ember F2:** hold-to-charge orb with a sphere-sweep projectile, bursting in a radius.
  - **Ember F3:** `dashTo` plus a fire-trail damage strip.
  - **Moonlight F1:** a 2-hit combo; the 2nd hit spawns a `waveLen` line hit.
  - **Moonlight F2 (RMB):** guard. Projectiles reflected during parry become player projectiles at ×1.5 (`reflected: true`), melee parry staggers, and blocking costs Spirit.
  - **Moonlight F3:** `blinkTo`.
  - Every hit: `gainSpirit(perHit)`; a Resonance hit gives ×2 damage and `+resonanceRefund`.
  - Moonlight hits route through `eclipse`.
  - Gray-box VFX: colored arcs, spheres and a line flash.
- [ ] **Step 4: Run tests** → PASS. **Manual check:** all 6 Forms fire against a target dummy, Q switches mid-combo, and Spirit/cooldowns gate correctly.
- [ ] **Step 5: Checkpoint.**

### Task 7: Lantern

**Files:**
- Create: `src/lantern/lantern.ts`
- Test: `tests/lantern.test.ts`

**Interfaces:**
- Produces: `inLight(playerPos: V2, p: V2): boolean`; `lightMult(playerPos, p): number` (1.25 or 1); `class Lantern { charges: number; flare(now): boolean; flareHits(playerPos, enemies): { id: number; push: V2 }[] }`; a view that attaches a warm `PointLight` (distance = radius) to the player.

- [ ] **Step 1: Failing tests:** `inLight` true at 7.9 and false at 8.1; `lightMult` is 1.25 or 1; `flare()` true 3 times, then false; `flareHits` returns only enemies inside 6 with an outward push of length 8.
- [ ] **Step 2–4:** run → FAIL, implement, run → PASS. FormRunner damage multiplies by `lightMult`.
- [ ] **Step 5: Checkpoint.**

### Task 8: Field, ruin island, boss square and breakables

**Files:**
- Create: `src/world/field.ts`, `src/world/breakables.ts`; Modify: `src/main.ts`

**Interfaces:**
- Produces: `buildField(scene, world, seed): { nestPoints: V2[]; bossSquare: { center: V2; radius: number }; playerSpawn: V2 }`; `class Breakables { add(kind: 'fence'|'stoneLantern'|'paperDoor', pos, rotY): void; hitAt(p: V3, radius: number, impulse: number): void; update(dt): void }`.

- [ ] **Step 1: Implement** a gently rolling heightfield about 200×200 m (Rapier heightfield collider), ~20k instanced grass blades with wind sway in the vertex shader, one ruin island (gray-box farmhouse walls, fence lines), and the boss square (a 30 m circle ringed with stone lanterns and hanging-mask boxes). Breakables are grouped boxes on one fixed collider. `hitAt` swaps them for dynamic piece bodies with an outward impulse, and the pieces despawn after 8 s. Melee arcs, the Ember orb burst and Flare call `hitAt`. Nest points are chosen with `rng(seed)`.
- [ ] **Step 2: Verify:** walk the field at 60 fps (check `renderer.info` and the Chrome performance panel), and slashing a fence breaks it into pieces.
- [ ] **Step 3: Checkpoint.**

### Task 9: Husk and Wailer

**Files:**
- Create: `src/enemies/ai.ts`, `src/enemies/enemies.ts`
- Test: `tests/ai.test.ts`

**Interfaces:**
- Consumes: Tasks 4–8.
- Produces: `type HuskState = 'idle'|'chase'|'grab'|'stagger'|'dead'`; `huskNext(s, ctx: { dist: number; staggered: boolean; hp: number; playerDodging: boolean; t: number }): HuskState`; `type WailerState = 'idle'|'reposition'|'cast'|'blind'|'dead'`; `wailerNext(s, ctx: { dist: number; inLight: boolean; castT: number; blinded: boolean; hp: number }): WailerState`; `class Enemies { list: Enemy[]; spawnNest(p: V2): void; update(dt, now, player, lantern): EnemyHit[]; applyHits(h: HitEvent[]): void }`.

- [ ] **Step 1: Failing tests:**
  - Husk: idle→chase when dist < 25; chase→grab when dist < 1.5; grab→chase when the player dodges; any→dead at hp ≤ 0.
  - Wailer: repositions when dist < 10 or > 14 or `inLight`; cast→idle after 1.2 s; blind blocks casting.
- [ ] **Step 2–3: Implement** the FSMs and the view:
  - Gray-box capsule meshes that steer directly toward or away from the player on the terrain.
  - The Wailer's mesh is hidden outside the lantern light, but its shots stay visible. Its cast telegraphs with a growing red glow.
  - Nests wake within 25 m.
- [ ] **Step 4: Tests PASS. Manual check:** parrying a Wailer shot reflects it and kills it; a Husk grab breaks with a dodge.
- [ ] **Step 5: Checkpoint.**

### Task 10: The Matron, phases 1–2

**Files:**
- Create: `src/boss/matron.ts`
- Test: `tests/matron.test.ts`

**Interfaces:**
- Produces: `type MatronPhase = 'asleep'|'masks'|'hearth'|'defeated'`; `class MatronBrain { phase; masks: number[]; hearthHp: number; litLanterns: number; wake(): void; hitMask(i: number, dmg: number): void; hitHearth(dmg: number): void; lightLantern(): void; tick(dt: number): void; nextAttack(rand: () => number): 'swipe'|'cry'|'pull'|'summon' }`; a view: a tall gray-box figure with 6 white mask boxes (each a hit target), a rib cage that opens, and an orange hearth sphere.

- [ ] **Step 1: Failing tests:**
  - Hearth damage is ignored in the `masks` phase.
  - Phase → `hearth` when 4 masks reach 0.
  - Broken masks remove their attack from `nextAttack` (with all 3 mask types broken, only `swipe` remains).
  - `lightLantern` caps at 3; `tick(1)` with 3 lit deals 30 to the hearth.
  - `defeated` at hearth 0.
  - `summon` respects a 15 s cooldown.
- [ ] **Step 2–3: Implement.** Hearth hits with the Ember element also call `lightLantern` once per lantern hit. Attacks: swipe (melee arc 20), cry (5-shot spread, reflectable), pull (2 s drag toward her), summon (3 Husks).
- [ ] **Step 4: Tests PASS. Manual check:** the full fight is beatable with Ember + Moonlight.
- [ ] **Step 5: Checkpoint.**

### Task 11: The night, HUD and end screens

**Files:**
- Create: `src/run/night.ts`, `src/ui/hud.ts`; Modify: `src/main.ts`
- Test: `tests/night.test.ts`

**Interfaces:**
- Produces: `class Night { t: number; bossAwake: boolean; outcome: 'running'|'won'|'lost'; tick(dt): void; t01(): number; resolve(playerDead: boolean, bossDefeated: boolean): void }`; `hud.update(state)`.

- [ ] **Step 1: Failing tests:**
  - `bossAwake` turns true at t = 420.
  - The timer freezes while the boss is awake.
  - `resolve(true, true)` → `won`; `resolve(true, false)` → `lost`.
  - `t01()` = t/600, clamped.
- [ ] **Step 2–3: Implement.** Night drives `setNightTime`. The HUD (DOM overlay) shows HP, a Spirit bar (flashes when a Form is refused), the active Style plus the carried pair, Form cooldown rings with the current key labels from the bindings, flare charges, a crosshair, the boss bar with mask pips, the night clock, and win/lose screens with "Try again" (reloads the run with a new seed).
- [ ] **Step 4: Tests PASS. Manual check:** a full run from spawn → nests → the boss wakes → win, and death → lose → retry.
- [ ] **Step 5: Checkpoint.**

### Task 12: Verification pass

- [ ] `npm test`, `npx tsc --noEmit` and `npm run build` all pass.
- [ ] Play 3 full runs in Chrome. In the performance panel the frame time stays ≤ 16.7 ms in the heaviest fight (Matron plus summoned Husks). Note any frames that drop.
- [ ] Walk through the Review Focus list by hand (blur while holding W, hide the tab for 10 s, corrupt the saved bindings in DevTools, cast without Spirit, rebind to Esc or to a used key).
- [ ] A separate reviewer subagent runs `code-reviewer` + `code-review-and-quality` on the whole diff.
- [ ] Report to Meinard: what feels fun and what doesn't, with the tuning values to change.
