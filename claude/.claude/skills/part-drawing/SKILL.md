---
name: part-drawing
description: Makes an engineering drawing sheet for a 3D-printed part, or an assembly sheet for a whole build, as a local HTML page, always in one house format (third-angle views, isometric, hatched section or parts list with balloons, dimensions, notes column, title block). Use when the user asks for a drawing, drawing sheet, technical drawing, dimensioned sketch, assembly or general-arrangement drawing, or "the same format", from an STL, an OpenSCAD part or a slicer project.
---

# Part drawing sheet

The reference sheet is `assets/example.html` (the leader-arm trigger). Every new sheet copies it and changes only content, never style. Do not edit colours, fonts or layout rules per sheet.

## Files

| File | Goes to | Purpose |
|---|---|---|
| `scripts/stl2js.py` | run it | STL (binary or ASCII) to `pages/parts/<name>.js`, so the page works from `file://` |
| `assets/drawing.js` | `pages/drawing.js` | `drawing(name)` → `view`, `dim`, `leader`, `centre`, `sectionLine`, `volume`, `bb` |
| `assets/drawing.css` | append to the project's shared CSS once | sheet, views, notes, title block |
| `assets/example.html` | `pages/<part>-drawing.html` | the part sheet to copy |
| `assets/example-assembly.html` | `pages/<name>-assembly.html` | the assembly sheet to copy |

## Workflow

1. Get an STL. From OpenSCAD: `openscad --export-format=binstl -D 'part="<part>"' -o /tmp/<part>.stl <file>.scad`. Export the part in its assembly position, not its print position. From a slicer project, ask the user to export the STL.
2. Run `python3 ~/.claude/skills/part-drawing/scripts/stl2js.py <part>.stl pages/parts/`. If the project already has a part-data build script, use that instead.
3. Copy `drawing.js` into `pages/` if it is missing or older. If the shared CSS has no `.sheet-wrap` rule, append `drawing.css`. If the project has no shared CSS, copy it as `pages/site.css`.
4. Copy `example.html` to `pages/<part>-drawing.html`. Replace:
   - `<title>`, `<h1>`, the meta line, the project line on the right.
   - the `parts/*.js` script tag and the `drawing("…")` name.
   - the five notes: Function, Print, Fixing, Not confirmed, Revisions.
   - every title-block cell.
   - the nav: add a link on every page if the project has a nav bar; remove the nav if not.
5. Read the bounding box: `node -e 'global.window={};require("./pages/parts/<name>.js");const a=window.PARTS["<name>"],m=[1e9,1e9,1e9],M=m.map(x=>-x);a.forEach((v,i)=>{m[i%3]=Math.min(m[i%3],v);M[i%3]=Math.max(M[i%3],v)});console.log(m,M)'`
6. Choose the views (table below). FRONT is the face with the most features. TOP goes above FRONT, RIGHT goes to the right of FRONT.
7. Add dimensions, leaders and the section (rules below).
8. Check it: screenshot with ego-browser at a 1520 px wide viewport, full page. Fix every overlap by changing `off`, `dx` or `dy`. Then `open` the page.

## Views

`D.view(id, dir, up)`: `dir` is the side the camera sits on, `up` is the screen-up axis. Example for a part whose main face looks toward −Y:

| View | dir | up | Screen right |
|---|---|---|---|
| FRONT | `[0,-1,0]` | `[0,0,1]` | +X |
| TOP | `[0,0,1]` | `[0,1,0]` | +X |
| RIGHT | `[1,0,0]` | `[0,0,1]` | +Y |
| ISOMETRIC | `[1,-1,0.9]` | `[0,0,1]` | — (`scale: 5`) |

Rotate the table if the main face points another way. Keep the three orthographic views at one scale, so they line up.

## Scale and size

- Default scale is 4 px per mm. The view boxes in the example fit a part up to about 50 × 70 mm.
- For a bigger part, pass `drawing(name, { scale: 3 })` or 2, and write the same value in the SCALE cell.
- If a view still does not fit, change its box `width`/`height` and the grid columns in an inline `style` on `.views`. Keep FRONT and TOP the same width, and FRONT and RIGHT the same height.

## Dimensions

- Give each overall size once: width under FRONT, height left of FRONT, depth under RIGHT or right of TOP.
- Use `D.leader` for holes, radii, hole circles and thread callouts. Write diameters as `Ø`, counts as `8 × Ø2.4`.
- Take every number from the source (SCAD parameters, the bounding box, a datasheet). Never measure pixels and never estimate. If a number is not known, leave it off and put it in "Not confirmed".
- `D.centre(v, v.P(x,y,z), px)` on every hole circle or axis.

## Section

- Cut through the feature a reader cannot see from outside: a joint between plates, a thread, a pocket.
- `clip: new THREE.Plane(n, c)` keeps points where `n·p + c ≥ 0`. Look at the kept side from the cut.
- Draw the cut on the view that shows it edge-on: `D.sectionLine(v, a, b, "A", [0, 1])`. The arrows point the way the section is seen.
- Name it `SECTION A-A`, with a one-line subtitle that says where the cut is.

## Notes column

Write facts from the project's own docs and code only, one short paragraph each, in plain English. Print: material, orientation, time and weight if a slice exists, then `solid volume <span id="vol">` (filled from `D.volume`).

## Assembly sheets

One assembly per sheet (for example one arm). Copy `assets/example-assembly.html`.

1. Export each item separately, in its assembled place, so each gets its own colour. In OpenSCAD, write one module that places every item and draws only the one asked for (see `arm_item()` in the leader-follower-arm `frame.scad`), then export `part="asm_<item>"` for each.
2. `drawing([{ name, color }, …], { scale })`. Printed parts use the default colour. Bought parts use `0x5d646c`. Use one other colour only where a part must stand out (a circuit board).
3. Pose it the way it works, not flat or straight out: use the project's own working pose (an assembly module's default joint angles), and write the angles in the meta line. Label each joint axis with a centre mark and a leader ("J2 55°").
4. Dimension only overall sizes and one reach (axis to tip). Give link lengths in the notes, since the links are not horizontal. No section.
5. `D.balloon(v, v.P(x,y,z), dx, dy, n)` on each listed item, mostly on FRONT. The same number may appear twice for repeated parts.
6. Parts list: numbered printed parts first (each linked to its part sheet), then bought parts, then screws without numbers. Total the screws from the Fixing notes on the part sheets.
7. Notes: Arrangement, Wiring or Power if relevant, Not confirmed, Revisions. Put any conflict between project docs in Not confirmed. Do not pick a side.
