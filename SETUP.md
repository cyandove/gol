# Setting up the Game of Life board in Second Life

This guide walks you through building the board in-world from the two scripts in this repo. It works the same in OpenSimulator. Budget about 10 minutes of setup plus a few minutes of automated linking.

> **Default board:** 15 × 15 tiles (225 prims), each tile 2 m × 2 m, for a 30 m × 30 m board. You can change the tile count later — see [Changing the tile count](#changing-the-tile-count), or just stretch the finished board to any size (see [Resizing the board in-world](#resizing-the-board-in-world)).

---

## Before you start

- You need **build rights** on the parcel where you'll assemble the board (it rezzes 224 temporary objects).
- Pick a clear, flat spot with at least a 30 m × 30 m footprint and some open space above it.
- Have both scripts ready to paste:
  - `gol_board_controller.lsl`
  - `gol_tile_positioner.lsl`

---

## Step 1 — Build the master tile

1. Rez a **box** prim.
2. Set its size to exactly **X = 2.0, Y = 2.0, Z = 0.1** (flat square). The Z (thickness) can be whatever you like; only X and Y must match `CELL = 2.0`.
3. Optionally give it a dark material/texture — live cells are colored and made to glow by the script, so a plain dark surface looks best.
4. Name the prim something like `GoL Board`.

This single prim will become the **root** of the finished board.

---

## Step 2 — Make the child tile object

The board clones itself from a copy of this same tile that lives in its inventory.

1. Take a **copy** of the tile you just built into your inventory (right-click → Take Copy).
2. Rename that inventory copy to **`GoL Tile`** — spelled and capitalized exactly like that.
3. Edit the `GoL Tile` object and add the **`gol_tile_positioner.lsl`** script to its contents.
   - Easiest way: rez the copy, drop the positioner script into it, then take it back and rename it to `GoL Tile` if needed.
4. Make sure the `GoL Tile` object is **Copy**-enabled (the controller rezzes 224 of them).

You now have a `GoL Tile` object containing the positioner script.

---

## Step 3 — Assemble the controller tile

1. Rez your master `GoL Board` tile (from Step 1) where you want the board's **lower-left corner** to sit. The board grows in the +X and +Y directions from this prim, following the prim's rotation.
2. Drop the **`GoL Tile`** object (from Step 2) into this tile's **inventory** (Contents tab). Confirm it's named exactly `GoL Tile`.
3. Add the **`gol_board_controller.lsl`** script to this tile's contents.

When the controller script starts it will say either *"Touch me to build the board."* (fresh) or quietly rebuild if it detects it's already a full board.

---

## Step 4 — Build the board

1. **Touch** the tile. As the owner you'll get a dialog: **Build the 15x15 board?**
2. Click **Build**.
3. Watch the local chat. The controller will:
   - Rez 224 tiles in a loose stack above the root.
   - Wait for each to teleport into its grid position.
   - Request **link permission** — click **Yes** when Second Life asks.
   - Link the tiles one at a time. **Second Life throttles this to about one link per second**, so a full board takes a few minutes. This is a one-time cost.
4. When it finishes you'll see: *"Board ready. PAINT mode…"*

> **Don't move or edit the board while it's linking.** Let the process finish. Progress messages appear every 25 links.

---

## Step 5 — Use it

Touch any tile **as the owner** to open the menu:

| Button | What it does |
|--------|--------------|
| **Toggle Cell** | Flips the last tile you touched on/off. |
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

Once the board is built you can change its physical size like any other object: edit the linkset and drag the stretch handles (or set a size on the root). The number of tiles never changes — they just get larger or smaller. Avatar detection and cell mapping read the board's live scale, so walking on it keeps lining up with the right cells at any size. You can stretch non-uniformly (wider than tall) too.

If you ever reset the script after resizing, it rebuilds its cell map from the current scale automatically — no need to return to the original size.

## Changing the tile count

Edit the top of `gol_board_controller.lsl` **before** building:

```lsl
integer COLS = 15;     // board is COLS x COLS tiles
float   CELL = 2.0;    // tile size in meters; MUST match the GoL Tile prim
```

Rules:

- **`COLS × COLS` must be ≤ 256** — Second Life allows at most 256 prims per linked object. 15×15 = 225 is a safe default; 16×16 = 256 is the absolute max.
- If you change **`CELL`**, rebuild the `GoL Tile` prim so its X and Y sizes match exactly, or tiles will overlap or leave gaps.
- After changing values, you must reassemble (the old linked board won't match the new size).

---

## Troubleshooting

**"Missing object 'GoL Tile' in my inventory."**
The controller can't find the child object. Confirm the object in the root's Contents is named exactly `GoL Tile` (case-sensitive) and contains the positioner script.

**Tiles rez but never take position.**
The positioner talks to the controller on channel `-77001`. Make sure nothing else in the region is spamming that channel, and that the parcel allows object rezzing and region-say. Each tile retries every 5 seconds, so give it a moment.

**Linking stops partway / some tiles never link.**
Linking is slow by design (~1/sec) and can be interrupted by lag or by you editing the board. If it stalls, the simplest fix is to delete the partial board and the stray tiles, then start over with a fresh controller tile. Avoid touching anything mid-assembly.

**Board looks scrambled or cells map to the wrong tiles.**
This usually means individual tiles were moved (edited) after assembly. Resizing the whole linkset is fine — that's handled automatically. If a tile was nudged out of its grid slot, reset the controller script (or rebuild) so it regenerates the cell→link map from current positions.

**Walking paints the wrong cell after I resized the board.**
Make sure you stretched the **whole linkset**, not an individual tile (the latter knocks one tile out of alignment). If detection still looks off right after a resize, reset the controller script so it rebuilds the cell map at the new scale.

**I reset the script and it didn't ask to rebuild.**
That's intended: if the object already has `COLS × COLS` prims, the controller assumes it's a finished board and just rebuilds its link map.

**Nothing happens when I set a speed in PAINT/LIFE.**
Make sure you actually entered a number greater than 0 in the Speed… box, and that you're not on an empty board — generations need live cells (or avatars) to do anything visible.

---

## Notes

- Changing the **owner** of the board automatically resets the script.
- Each board derives its menu channel from its own prim key, so you can run several boards in one region without their dialogs interfering.
- The whole board is one linked object once built, so you can move, rotate, or take it like any other build (just don't take it mid-assembly).
