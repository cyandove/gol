# Ideas / future work

A parking lot for features and refactors we've discussed but not built. Each
entry should be self-contained enough to act on cold.

---

## Reduce Land Impact via an 8-face mesh — IMPLEMENTED (0.1.0-mesh, 16×16)

> **Done.** Shipped on branch `investigate-mesh`: the board now renders 16×16 =
> 256 cells on **32 eight-face strip meshes** (~15 LI). 16 was chosen over the
> original 15 so each row tiles into exactly two 8-cell strips (no wasted face
> from the old uneven 8+7). The mesh itself is an external asset — spec in
> [MESH.md](MESH.md) — and the LSL reconciles with its face numbering through the
> single `FACE_ORDER` list in `gol_board_controller.lsl`. The notes below are the
> original design record.

**Motivation:** the board was 225 legacy prims ≈ **225 Land Impact**.
That's a large chunk of a parcel's allowance. The goal is to cut LI while
keeping the full 15×15 resolution, native (always-visible) rendering, glow, and
avatar-walk detection.

**Key facts about LI:**
- Legacy prims are ~1 LI each → 225 LI.
- Mesh LI is `max(download, physics, server weight)`. **Server weight is ~0.5
  per linked prim** — a floor you can't get under regardless of geometry.
- Therefore just converting the existing tiles to mesh planes only roughly
  *halves* LI (~110), because the 0.5/prim server floor scales with prim count.
- **A single object caps at 8 colorable material faces.** So the real lever is
  fewer prims, and the floor for full independent per-cell coloring is
  `225 ÷ 8 ≈ 30 prims → ~15 LI` (~15× reduction).

| Approach | Prims | Rough LI |
|---|---|---|
| Current (legacy prims) | 225 | ~225 |
| Convert tiles to mesh planes | 225 | ~110 |
| **8-face mesh, ~8 cells/prim** | **~30** | **~15** |
| MOAP (media) single prim | 1 | ~1 (see note) |

**Recommended approach — 8-face strip mesh (~30 prims, ~15 LI):**
- Model a custom mesh that is a **1×8 horizontal strip**: 8 coplanar quads, each
  its own material/face. For the 15-wide board, two strips cover a row (8 + 7),
  so 2 × 15 = **30 prims**. (Modeling + upload is the one step that must happen
  outside LSL — trivial in Blender or cheap to commission.)

**LSL changes required (writable once the mesh's face numbering is known):**
- `gLinkMap` becomes a cell → *(prim link, face index)* map instead of cell →
  link.
- `renderDiff` / `renderDance` / `renderAll` set `PRIM_COLOR` / `PRIM_GLOW` per
  **face index** (not `ALL_SIDES`).
- Touch handling uses `llDetectedTouchFace()` together with the touched link to
  resolve the cell.
- Self-assembly (`startBuild` / positioner) rezzes and places **30 strips**
  instead of 225 tiles; the positioner computes a strip's slot from its index.
- Avatar detection (`avatarRows`) is **unchanged** — it's position-based and
  reads live `llGetScale()`, so it doesn't care how cells map to prims.
- The checkerboard `gridShade()` still works (it's per-cell parity, applied at
  the point each face's color is written).

**Trade-offs / open questions:**
- Per-face `llSetLinkPrimitiveParamsFast` calls: confirm the chunking still
  batches well across (link, face) pairs.
- The 15-wide row tiling is uneven (8 + 7); the second strip leaves one face
  unused. Fine, just don't map a cell to it.
- Touch face numbering depends on how the mesh is authored — needs to be pinned
  down with the actual asset.

**Lower-LI alternative — MOAP (Media on a Prim), ~1 LI, 1 prim:**
- One prim face shows an HTML page that draws the 15×15 grid, driven by the LSL
  sim. Lowest possible LI and you'd get smooth color/fades for free.
- **Caveat (likely a dealbreaker for a shared build):** media is not reliably
  visible to everyone — viewers must have media enabled, be in range, and allow
  auto-play. Also heavier per-viewer, and needs a hosted page or the prim acting
  as an HTTP server that the page polls.

**Status:** implemented at 16×16 (see the note at the top of this section). The
one remaining manual step is authoring/uploading the `GoL Strip` mesh per
[MESH.md](MESH.md); if its faces upload in a different order, adjust `FACE_ORDER`.
