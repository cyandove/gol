# Setting up the Game of Life board in Second Life

This guide walks you through building the board in-world from the scripts in this repo. It works the same in OpenSimulator. Budget about 10 minutes of setup plus ~30 seconds of automated linking.

> **Default board:** 16 × 16 cells (256) rendered on **32 strip meshes** (each an 8-cell strip, 16 m × 2 m), for a 32 m × 32 m board (~15 Land Impact). You can stretch the finished board to any size later (see [Resizing the board in-world](#resizing-the-board-in-world)).

> **You must supply a mesh.** The 8-face `GoL Strip` mesh can't be made in LSL — model and upload it first per **[MESH.md](MESH.md)**. Everything below assumes you have it.

---

## Before you start

- You need **build rights** on the parcel where you'll assemble the board (it rezzes 31 temporary strips).
- Pick a clear, flat spot with at least a 32 m × 32 m footprint and some open space above it.
- Have the **`GoL Strip` mesh** uploaded (see [MESH.md](MESH.md)) and the scripts ready to paste:
  - `gol_board_controller.lsl`
  - `gol_assembler.lsl`
  - `gol_tile_positioner.lsl`

---

## Step 1 — Rez the master strip

1. Rez your uploaded **`GoL Strip`** mesh (from [MESH.md](MESH.md)).
2. Confirm its size is **X = 16.0, Y = 2.0** (8 cells × one cell at `CELL = 2.0`); Z (thickness) can be anything. The positioner also sets this at build time, but the **root** strip is sized by you, so get it right here.
3. Optionally give it a dark base material — live cells are colored and made to glow by the script, so a plain dark surface looks best.
4. Name the prim something like `GoL Board`.

This strip becomes the **root** of the finished board — it is strip 0 (row 0, the left half).

---

## Step 2 — Make the child strip object

The board clones itself from a copy of the strip that lives in its inventory.

1. Take a **copy** of the strip you just rezzed into your inventory (right-click → Take Copy).
2. Rename that inventory copy to **`GoL Strip`** — spelled and capitalized exactly like that.
3. Edit the `GoL Strip` object and add the **`gol_tile_positioner.lsl`** script to its contents.
   - Easiest way: rez the copy, drop the positioner script into it, then take it back and rename it to `GoL Strip` if needed.
4. Make sure the `GoL Strip` object is **Copy**-enabled (the assembler rezzes 31 of them).

You now have a `GoL Strip` object containing the positioner script.

---

## Step 3 — Assemble the controller strip

1. Rez your master `GoL Board` strip (from Step 1) where you want the board's **lower-left corner region** to sit. The board grows in the +X and +Y directions from this prim, following the prim's rotation. (The root strip is centered on its own 8 cells.)
2. Drop the **`GoL Strip`** object (from Step 2) into this strip's **inventory** (Contents tab). Confirm it's named exactly `GoL Strip`.
3. Add both **`gol_board_controller.lsl`** and **`gol_assembler.lsl`** scripts to this strip's contents.

When the controller script starts it will say either *"Touch me to build the board."* (fresh) or quietly rebuild if it detects it's already a full board.

---

## Step 4 — Build the board

1. **Touch** the strip. As the owner you'll get a dialog: **Build the 16x16 board?**
2. Click **Build**.
3. Watch the local chat. The assembler will:
   - Rez 31 strips in a loose stack above the root.
   - Wait for each to size and teleport into its slot.
   - Request **link permission** — click **Yes** when Second Life asks.
   - Link the strips one at a time. **Second Life throttles this to about one link per second**, so 32 strips take roughly half a minute. This is a one-time cost.
4. When it finishes you'll see: *"Board ready. PAINT mode…"*

> **Don't move or edit the board while it's linking.** Let the process finish. Progress messages appear every 25 links.

---

## Step 5 — Use it

Touch any cell **as the owner** to open the menu:

| Button | What it does |
|--------|--------------|
| **Toggle Cell** | Flips the last cell you touched on/off. |
| **Mode** | Cycles **PAINT → LIFE → DRAW → PAINT**. |
| **Colors** | Cycles the color scheme: **Classic** (solid green) → notecard age heatmaps (default **Dance**, **Neon**) → **Rainbow** (diagonal rainbow that scrolls on its own, even while paused) → back to Classic. |
| **Step** | Advances exactly one generation. |
| **Speed…** | Opens a text box; enter generations per minute (**0 = paused**, max 240). |
| **Reset** | Clears the whole board. |
| **Save** | Prints a `GOL1:` state string to chat for you to copy. |
| **Load** | Opens a text box; paste a `GOL1:` string to restore a board. |
| **Public Menu** | (Owner only) Toggles whether visitors get the full menu. |

**Modes at a glance:**

- **PAINT** — generations run when Speed > 0; an avatar standing on a cell keeps it alive.
- **LIFE** — generations run when Speed > 0; avatars count as live neighbors (proximity).
- **DRAW** — like PAINT, but also paints a continuous trail as avatars walk, between generations. With Speed 0 it's a pure drawing canvas.

**Getting started quickly:** open the menu, choose **Speed…**, enter something gentle like `20`, then walk onto the board (PAINT/LIFE/DRAW) or use **Toggle Cell** to seed a pattern and watch it evolve.

**Visitors:** by default, non-owners can't open the menu — they paint cells by **touching** them (in DRAW mode, touch only paints alive; in PAINT/LIFE it toggles). Turn on **Public Menu** to give everyone the full controls.

---

## Customizing the color schemes

The age-heatmap schemes (Dance, Neon, and any you invent) are defined in a notecard, so you can recolor the dance floor without touching the script:

1. Create a notecard named exactly **`GoL Palettes`** and drop it into the board's Contents.
2. Add one line per scheme:
   ```
   Name = <r,g,b> ; <r,g,b> ; <r,g,b> ; <r,g,b> ; <r,g,b> | glow
   ```
   The five colors are for cells aged **newborn, +1, +2–3, +4–6, and +7+ generations** (the last is the steady color of long-lived cells). Each color is an `<r,g,b>` vector (0.0–1.0). The optional `| glow` sets prim glow (defaults to 0.2). Lines starting with `#` are ignored.
3. Save the notecard. The board re-reads it automatically on any inventory change, so your edits apply right away.

The repo file [`GoL Palettes.txt`](GoL%20Palettes.txt) is a ready-to-paste template containing the two defaults. **Classic** (solid green) and **Rainbow** (the scrolling diagonal rainbow) are built-in, always available from the menu, and not listed in the notecard. If no `GoL Palettes` notecard is present, the board falls back to the built-in Dance and Neon age-heatmap schemes.

## Resizing the board in-world

Once the board is built you can change its physical size like any other object: edit the linkset and drag the stretch handles (or set a size on the root). The number of strips never changes — they just get larger or smaller. Avatar detection and cell mapping read the board's live scale, so walking on it keeps lining up with the right cells at any size. You can stretch non-uniformly (wider than tall) too.

If you ever reset the script after resizing, it rebuilds its strip map from the current scale automatically — no need to return to the original size.

## Changing the board size

Edit the top of `gol_board_controller.lsl` **before** building, and mirror the same `COLS`, `STRIP_W`, and `CELL` in `gol_assembler.lsl`:

```lsl
integer COLS = 16;     // board is COLS x COLS cells
integer STRIP_W = 8;   // cells per strip mesh (its 8 material faces)
integer STRIPS = 32;   // = COLS * COLS / STRIP_W
float   CELL = 2.0;    // per-cell spacing in meters (set in the assembler)
```

Rules:

- **`COLS` should be a multiple of `STRIP_W` (8)** so rows tile evenly into strips. 16 gives two strips per row (32 strips total). A 24×24 board would be 72 strips.
- Because cells are faces, the prim count is `COLS × COLS / STRIP_W`, far below Second Life's 256-link cap — so you have far more headroom than the old one-prim-per-cell limit of 15×15.
- If you change **`CELL`**, the root strip must be sized to `STRIP_W × CELL` (X) by `CELL` (Y); child strips self-size at build time.
- After changing values, you must reassemble (the old linked board won't match the new size).

---

## Troubleshooting

**"Missing object 'GoL Strip' in my inventory."**
The assembler can't find the child object. Confirm the object in the root's Contents is named exactly `GoL Strip` (case-sensitive) and contains the positioner script.

**Strips rez but never take position.**
The positioner talks to the assembler on channel `-77001`. Make sure nothing else in the region is spamming that channel, and that the parcel allows object rezzing and region-say. Each strip retries every 5 seconds, so give it a moment.

**Linking stops partway / some strips never link.**
Linking is slow by design (~1/sec) and can be interrupted by lag or by you editing the board. If it stalls, the simplest fix is to delete the partial board and the stray strips, then start over with a fresh controller strip. Avoid touching anything mid-assembly.

**Board looks scrambled, mirrored, or cells map to the wrong faces.**
If a whole strip is misplaced, it was likely edited after assembly — reset the controller script (or rebuild) so it regenerates the strip→link map from current positions. If instead cells are **mirrored or shuffled *within* each strip**, the mesh's faces are numbered differently than assumed — fix the `FACE_ORDER` list in `gol_board_controller.lsl` (see [MESH.md](MESH.md)).

**Walking paints the wrong cell after I resized the board.**
Make sure you stretched the **whole linkset**, not an individual strip (the latter knocks a strip out of alignment). If detection still looks off right after a resize, reset the controller script so it rebuilds the strip map at the new scale.

**I reset the script and it didn't ask to rebuild.**
That's intended: if the object already has `STRIPS` prims, the controller assumes it's a finished board and just rebuilds its link map.

**Nothing happens when I set a speed in PAINT/LIFE.**
Make sure you actually entered a number greater than 0 in the Speed… box, and that you're not on an empty board — generations need live cells (or avatars) to do anything visible.

---

## Notes

- Changing the **owner** of the board automatically resets the script.
- Each board derives its menu channel from its own prim key, so you can run several boards in one region without their dialogs interfering.
- The whole board is one linked object once built, so you can move, rotate, or take it like any other build (just don't take it mid-assembly).
