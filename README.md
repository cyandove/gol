# Game of Life for Second Life

A self-assembling, interactive Conway's Game of Life board for **Second Life** and **OpenSimulator**, written in LSL. The 16×16 board renders on **32 eight-face strip meshes** (~15 Land Impact) instead of one prim per cell. Drop the scripts into a strip prim, touch it once, and it rezzes and links the whole board on its own. Avatars then drive the simulation by walking on the board or touching cells.

![LSL](https://img.shields.io/badge/language-LSL-blue) ![version](https://img.shields.io/badge/version-0.1.0--mesh-green)

> **Requires a mesh asset.** The 8-face strip mesh must be modeled and uploaded to Second Life (it can't be made in LSL). See **[MESH.md](MESH.md)** for the spec.

---

## What it does

The board is a grid of glowing cells, drawn as the colorable faces of 32 strip meshes. Live cells light up green and glow; dead cells are dark. A built-in menu lets the owner control the simulation, and avatars standing on or touching the board interact with it in real time.

There are **three modes**, all of which run Conway generations (B3/S23) when the speed is above zero. They differ only in how avatars above the board affect cells:

| Mode | Generations | How avatars matter |
|------|-------------|--------------------|
| **PAINT** | Run when Speed > 0 | An avatar standing on a cell forces that cell alive each generation. |
| **LIFE** | Run when Speed > 0 | Avatars count as live neighbors — each cell adds the avatar presence in the 3×3 column above it to its neighbor count. |
| **DRAW** | Run when Speed > 0 | Same step rules as PAINT, **plus** a fast paint pass between generations so walking leaves a continuous trail. With Speed 0 it's a pure drawing canvas. |

**Color schemes** (cycled from the menu, independent of mode):

- **Classic** — live cells are solid green.
- **Dance** — a "dance floor" age heatmap: each live cell is tinted by how many generations it has survived — **white** (newborn) → **yellow** → **orange** → **magenta** → a steady **deep blue** for long-lived cells. Stable structures glow a constant color while churn sparkles through the warm hues.
- **Neon** — the same age heatmap with a neon-sign palette and a brighter glow: **cyan** (newborn) → **magenta** → **lime** → **violet** → a steady **orange**.
- **Rainbow** — a built-in scheme that ignores age: live cells take a diagonal rainbow band (red → violet) that **scrolls on its own timer**, flowing across the board even while the simulation is paused. Always the last scheme in the cycle.

A faint **checkerboard shading** dims alternate cells slightly in every scheme, so adjacent same-colored cells stay visually distinct and the empty board shows a subtle grid. Tunable via `GRID_SHADE` in the script (set it to `1.0` to turn off).

The age-heatmap palettes (Dance, Neon, and any you add) are **defined in a notecard**, not hardcoded. Drop a notecard named `GoL Palettes` into the board (see [`GoL Palettes.txt`](GoL%20Palettes.txt) for the format and defaults); the board reads it on load and re-reads it whenever its inventory changes, so edits apply live. With no notecard, the two built-in defaults are used. Classic is always available.

Other features:

- **Self-assembly** — one touch rezzes the 31 child strips; they teleport into place and link themselves into the board.
- **Low Land Impact** — 32 strip meshes (~15 LI) render 256 cells, versus ~225 LI for one prim per cell.
- **Resizable in-world** — stretch the finished linkset to any size; cell detection follows the live scale, so the board keeps working at any footprint.
- **In-world menu** — toggle a cell, switch mode, single-step, set speed, reset, and save/load board state.
- **Save / Load** — export the board as a compact `GOL1:` string and paste it back later.
- **Public mode** — optionally let visitors use the full menu; otherwise visitors just paint cells by touch.
- **Crash-safe** — a script reset on an already-built board rebuilds its link map automatically instead of re-rezzing.

---

## Repository contents

| File | Goes in | Purpose |
|------|---------|---------|
| [`gol_board_controller.lsl`](gol_board_controller.lsl) | The root strip prim | Runs the simulation, menu, and rendering. |
| [`gol_assembler.lsl`](gol_assembler.lsl) | The root strip prim | One-time rez/teleport/link of the 32 strips, then hands the linkset to the controller. |
| [`gol_tile_positioner.lsl`](gol_tile_positioner.lsl) | The `GoL Strip` object in the root's inventory | On rez, teleports a child strip to its slot, then self-deletes after linking. |
| [`MESH.md`](MESH.md) | — | Spec for the 8-face `GoL Strip` mesh you must model & upload. |
| [`BLENDER.md`](BLENDER.md) | — | Step-by-step Blender walkthrough for building that mesh. |
| [`GoL Palettes.txt`](GoL%20Palettes.txt) | (template) | Example/default color-scheme notecard. Paste into an in-world notecard named `GoL Palettes`. |
| [`SETUP.md`](SETUP.md) | — | Step-by-step in-world setup instructions. |
| `VERSION` | — | Current version string. |

---

## Quick start

1. Model & upload the 8-face strip mesh per **[MESH.md](MESH.md)** (16 m × 2 m, 8 faces).
2. Put a copy of that strip (containing `gol_tile_positioner.lsl`) into a prim's inventory, named exactly **`GoL Strip`**.
3. Add `gol_board_controller.lsl` and `gol_assembler.lsl` to that root strip.
4. Touch the strip → **Build**. Wait while the board assembles and links (~1 second per strip, ~30 s one-time cost).
5. Touch any cell (as owner) for the menu. Set a **Speed**, pick a **Mode**, and walk on the board.

Full details, including the mesh spec, the 256-link limit, and troubleshooting, are in **[SETUP.md](SETUP.md)**.

---

## Configuration

Values at the top of [`gol_board_controller.lsl`](gol_board_controller.lsl) define the board (mirror `COLS`, `CELL`, and `STRIP_W` in [`gol_assembler.lsl`](gol_assembler.lsl)):

```lsl
integer COLS = 16;     // board is COLS x COLS cells (256), on STRIPS strip meshes
integer STRIP_W = 8;   // cells per strip mesh (its 8 material faces)
integer STRIPS = 32;   // = COLS * COLS / STRIP_W : strip prims (~15 LI)
float   CELL = 2.0;    // per-cell spacing in meters (build-time, in the assembler)
```

Because cells are faces (8 per prim), the board uses only **32 prims** — far under Second Life's 256-link cap — so 16×16 is comfortable where one-prim-per-cell was capped at 15×15. `COLS` should be a multiple of `STRIP_W`. The `FACE_ORDER` list reconciles the LSL with however the mesh's faces are numbered (see [MESH.md](MESH.md)).

---

## How assembly works

The assembler and positioner coordinate over region channel **`-77001`**:

1. The assembler rezzes 31 copies of `GoL Strip`, passing each a strip index via `start_param`.
2. Each strip says `HELLO|<index>`; the assembler replies with `CFG|<origin>|<rot>|<cell>|<cols>|<strip_w>`.
3. The strip computes its slot (row, half), sizes itself to `STRIP_W*CELL × CELL`, teleports there with `llSetRegionPos`, and reports `INPLACE|<index>`.
4. Once all strips report in, the assembler requests link permission and links them one by one (SL throttles this to ~1 link/second).
5. After linking, each positioner deletes itself, and the controller builds its strip → link-number map (faces are derived) and starts the board.

The menu/dialog channel is derived per-object from the prim key, so multiple boards in the same region won't collide.

---

## License

No license file is included yet. Add one before distributing if you intend others to reuse it.
