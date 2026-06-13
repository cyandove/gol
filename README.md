# Game of Life for Second Life

A self-assembling, interactive Conway's Game of Life board for **Second Life** and **OpenSimulator**, written in LSL. Drop two scripts into a single tile prim, touch it once, and it rezzes and links a full 15×15 board on its own. Avatars then drive the simulation by walking on the board or touching cells.

![LSL](https://img.shields.io/badge/language-LSL-blue) ![version](https://img.shields.io/badge/version-0.0.10-green)

---

## What it does

The board is a grid of glowing tiles. Live cells light up green and glow; dead cells are dark. A built-in menu lets the owner control the simulation, and avatars standing on or touching the board interact with it in real time.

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

- **Self-assembly** — one touch rezzes all 224 child tiles; they teleport into place and link themselves into the board.
- **Resizable in-world** — stretch the finished linkset to any size; cell detection follows the live scale, so the board keeps working at any footprint.
- **In-world menu** — toggle a cell, switch mode, single-step, set speed, reset, and save/load board state.
- **Save / Load** — export the board as a compact `GOL1:` string and paste it back later.
- **Public mode** — optionally let visitors use the full menu; otherwise visitors just paint cells by touch.
- **Crash-safe** — a script reset on an already-built board rebuilds its link map automatically instead of re-rezzing.

---

## Repository contents

| File | Goes in | Purpose |
|------|---------|---------|
| [`gol_board_controller.lsl`](gol_board_controller.lsl) | The root tile prim | Runs the simulation, menu, assembly, and rendering. |
| [`gol_tile_positioner.lsl`](gol_tile_positioner.lsl) | The `GoL Tile` object in the root's inventory | On rez, teleports a child tile to its grid slot, then self-deletes after linking. |
| [`GoL Palettes.txt`](GoL%20Palettes.txt) | (template) | Example/default color-scheme notecard. Paste into an in-world notecard named `GoL Palettes`. |
| [`SETUP.md`](SETUP.md) | — | Step-by-step in-world setup instructions. |
| `VERSION` | — | Current version string. |

---

## Quick start

1. Build a 2 m × 2 m flat tile prim.
2. Put a copy of that tile (containing `gol_tile_positioner.lsl`) into its own inventory, named exactly **`GoL Tile`**.
3. Add `gol_board_controller.lsl` to the root tile.
4. Touch the tile → **Build**. Wait while the board assembles and links (about one second per tile, a one-time cost).
5. Touch any tile (as owner) for the menu. Set a **Speed**, pick a **Mode**, and walk on the board.

Full details, including the exact prim sizes, the 256-link limit, and troubleshooting, are in **[SETUP.md](SETUP.md)**.

---

## Configuration

Two values at the top of [`gol_board_controller.lsl`](gol_board_controller.lsl) define the board. They must be consistent with the tile prim you build:

```lsl
integer COLS = 15;     // board is COLS x COLS tiles (225 prims, under the 256 link cap)
float   CELL = 2.0;    // tile size in meters; must match the GoL Tile prim
```

`COLS × COLS` must stay at or below **256** (Second Life's link limit per object). At `COLS = 15` that's 225 prims. If you change `CELL`, the `GoL Tile` prim must be exactly that size in X and Y.

---

## How assembly works

The two scripts coordinate over region channel **`-77001`**:

1. The controller rezzes 224 copies of `GoL Tile`, passing each a cell index via `start_param`.
2. Each tile says `HELLO|<index>`; the controller replies with `CFG|<origin>|<rot>|<cell>|<cols>`.
3. The tile computes its grid slot, teleports there with `llSetRegionPos`, and reports `INPLACE|<index>`.
4. Once all tiles report in, the controller requests link permission and links them one by one (SL throttles this to ~1 link/second).
5. After linking, each positioner deletes itself, and the controller builds its cell-index → link-number map and starts the board.

The menu/dialog channel is derived per-object from the prim key, so multiple boards in the same region won't collide.

---

## License

No license file is included yet. Add one before distributing if you intend others to reuse it.
