# The `GoL Strip` mesh asset

The board renders 16 × 16 = 256 cells on **32 strip meshes** instead of 256
individual prims. Each strip is one prim carrying **8 cells as 8 independent
material faces**, which is what keeps the whole board at **~15 Land Impact**
(vs ~225 for one-prim-per-cell) while still coloring every cell independently.

This one asset must be **modeled and uploaded to Second Life** — it cannot be
created in LSL. Everything else (assembly, rendering, touch) is in the scripts.

> **Step-by-step Blender walkthrough:** see **[BLENDER.md](BLENDER.md)**. The spec
> below is the reference; BLENDER.md is the how-to.

## Specification

Model a **flat 1 × 8 strip of 8 coplanar square quads**:

| Property | Value |
|---|---|
| Layout | 8 squares in a row, edge to edge, all coplanar |
| Plane / facing | lies in local **XY**, top surface faces **+Z** (up) |
| Long axis | local **X** — 8 cells |
| Short axis | local **Y** — 1 cell |
| Pivot / origin | the strip's **geometric center** |
| Material faces | **8**, one per cell — each square its **own material** |
| Face numbering | **0…7 left → right along +X** (face `f` = the `f`-th cell) |
| Authored size | **16 m (X) × 2 m (Y)** × thin Z, for the default `CELL = 2.0` |

Each of the 8 cells must be a **separate material/face** so the controller can
call `llSetLinkPrimitiveParamsFast(link, [PRIM_COLOR, f, ...])` and light exactly
one cell. Second Life supports up to 8 faces per object, which is the whole point
of the 8-wide strip. A dark base material reads best — live cells are colored and
glowed by the script.

If the mesh uploads with glTF/PBR materials (Second Life's glTF importer does
this), legacy `PRIM_COLOR`/`PRIM_GLOW` would be hidden behind them — so the
controller clears the glTF material from every face at build time
(`PRIM_RENDER_MATERIAL … NULL_KEY`), reverting each to legacy where its rendering
works. Nothing to do in the mesh; just don't be surprised when imported colors
vanish once the board starts.

> The positioner calls `llSetScale` to force each strip to `STRIP_W*CELL × CELL`
> at build time, so a slightly-off upload size self-corrects; author close to
> 16 × 2 anyway so the root prim (which you size by hand) matches.

## If the upload's faces come out in a different order

Face numbering depends on how the mesh is authored, so the mapping is **not
hard-coded**. In `gol_board_controller.lsl` there is exactly one knob:

```lsl
list FACE_ORDER = [0, 1, 2, 3, 4, 5, 6, 7];  // in-strip column -> mesh face
```

`FACE_ORDER[c]` is the mesh face that should light for the `c`-th cell of a strip
(counting +X). If a test pattern (e.g. a single glider) renders **mirrored or
scrambled along a strip**, reorder this list to match the real asset — reverse it
if the faces run −X, or list the actual face numbers. Nothing else changes: the
touch mapping, avatar detection, and assembly all derive from `FACE_ORDER`,
`STRIP_W`, and the strip's position.

## Turning it into the `GoL Strip` object

1. Upload the mesh; rez it in-world.
2. Add `gol_tile_positioner.lsl` to its Contents.
3. Take a **copy** into inventory, named exactly **`GoL Strip`**, Copy-enabled.
4. Drop that `GoL Strip` object into the **root** strip's Contents.

See [SETUP.md](SETUP.md) for the full in-world build.
