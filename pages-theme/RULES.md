# Page rules

Every page, sketch or artifact follows these rules. `base.css` holds the look; this file holds the rest.

## Content
1. Answer first. The first screen says the result; detail goes in a `<details>` fold.
2. One phone screen (390 px wide) before the first fold.
3. Sentence case. No all-caps labels, no label above every heading, no `→` on links.
4. Words name what the reader knows, not how the system is built.

## Look
5. Link `base.css` first: `<link rel="stylesheet" href="base.css">`. `page-drop` puts the current copy next to the page, so it works on the server and from `file://`.
6. A project's own CSS file holds only what `base.css` lacks, scoped under one body class (`<body class="factory">`).
7. Use the tokens (`var(--oil)`, `var(--stone)` …), never new colours. `--oil` is the only accent: one use per screen.
8. Numbers in tables right-aligned (`td.num`). Bars use `.bar > i` with an inline width.

## Proof
9. Open the page in a real browser at 390 px, light and dark, and look at a screenshot before you give the URL.
10. Data comes from an embedded `.js` file or inline, never `fetch`. Keep embedded scripts in an IIFE: a top-level name such as `top` or `name` clashes with `window` and kills the script.
