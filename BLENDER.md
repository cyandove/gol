# Modeling the `GoL Strip` mesh in Blender

Step-by-step for building the 8-face strip mesh that [MESH.md](MESH.md) specifies,
then uploading it to Second Life. Written for **Blender 4.x–5.x**, exporting **glTF
(`.glb`)** — the format Second Life's 2025.05 "glTF Mesh Import" release accepts
(Blender 5.0 dropped the old Collada `.dae` exporter). No prior modeling needed —
the shape is just a flat strip cut into 8 squares.

**The one rule that matters:** in Second Life, a mesh's **face numbers come from
its material-slot order** — the first material slot is face 0, the second is
face 1, and so on. So the whole job is: make 8 material slots and assign them to
the 8 cells **left → right along +X**. Do that and the controller's default
`FACE_ORDER = [0,1,2,3,4,5,6,7]` is already correct.

---

## 1. Start clean

1. Open Blender, **File → New → General**.
2. Delete the default cube: hover the viewport, press **X → Delete**.

## 2. Add the plane and size it to 16 × 2 m

1. **Add → Mesh → Plane**. You get a 2 × 2 m plane centered on the origin.
2. Make it 16 m long in X (8 cells of 2 m): press **S, X, 8, Enter** (scales X ×8).
3. **Apply the scale** so Second Life reads real dimensions: **Object → Apply →
   Scale** (or **Ctrl+A → Scale**). Check the N-panel (**N** → *Item → Dimensions*):
   it should read **X = 16 m, Y = 2 m, Z = 0**.

The plane is centered on the origin, so its **pivot is already at the geometric
center** — exactly what the spec wants. Don't move it.

## 3. Cut it into 8 cells

1. Enter **Edit Mode** (**Tab**).
2. **Ctrl+R** to start a loop cut. Move the mouse until the preview cut line runs
   **across the short (Y) direction** — i.e. it slices the long X axis.
3. **Scroll up to 7 cuts** (you'll see 7 parallel lines splitting the strip into 8),
   **left-click**, then **right-click** (or **Esc**) to drop them **evenly spaced**
   without sliding.

You now have **8 square faces** in a row, each 2 × 2 m.

## 4. Point the faces up (+Z)

1. Still in Edit Mode, select all (**A**).
2. **Mesh → Normals → Recalculate Outside** (**Shift+N**).
3. Verify: enable the overlay **Face Orientation** (Overlays dropdown → *Face
   Orientation*). The top should read **blue** (front face up). If it's **red**,
   flip: **Mesh → Normals → Flip**. Turn the overlay back off when done.

## 5. UV unwrap (required for upload)

1. Select all (**A**).
2. **U → Unwrap** (in Blender 4.3+ this appears as **Unwrap Angle Based** — pick
   that one). Second Life refuses meshes with no UV map; any unwrap is enough. The
   strip is flat, so all the Unwrap variants (Angle Based / Conformal / Minimum
   Stretch) give the same result, and the layout is never seen — the script colors
   faces solidly.

## 6. Make 8 materials — one per cell, in +X order

This is the important step. Go to the **Material Properties** tab (the checkered
sphere icon).

1. Click **+ New** to add the first material. Rename it **`cell_0`**.
2. Click the **+** next to the slot list to add a slot, then **+ New** →
   **`cell_1`**. Repeat until you have **8 slots: `cell_0` … `cell_7`**, in that
   order top to bottom. (Slot order = SL face order, so keep them 0→7.)
3. Give each slot a **distinct Base Color** (e.g. cell_0 red → cell_7 violet). SL
   imports these as per-face glTF/PBR colors, so they show on the uploaded mesh —
   handy for eyeballing face order in step 10. (The script recolors cells at
   runtime, so the exact colors don't matter for the finished board — see the note
   below.) The **8 slots themselves are what matter** — they become the 8 SL faces.

   > **PBR vs the script:** those imported colors are *PBR* materials, and the
   > board paints with legacy `PRIM_COLOR`/`PRIM_GLOW`, which don't show through a
   > PBR face. The controller handles this: on build it clears the glTF material
   > from every face (reverting to legacy) before it starts painting. So your
   > Blender colors are visible on the raw mesh but get replaced the moment the
   > board initializes — exactly what we want.
4. Now assign each cell face to its slot, **left (−X) to right (+X)**:
   - Enter **Edit Mode** (**Tab**), switch to **Face select** (press **3**).
   - Click the **left-most** face (the one at the **−X** end).
   - In Material Properties, select slot **`cell_0`** and click **Assign**.
   - Select the next face to its right, pick **`cell_1`**, **Assign**. Continue
     rightward through **`cell_7`** on the **+X-most** face.

> **Why left = face 0:** in the board, a strip carries cells x = 0…7 with cell 0 at
> the −X end, and the controller expects face `f` to be the `f`-th cell along +X.
> Assigning `cell_0` to the −X-most face makes SL's face 0 land on cell 0.

## 7. Give it a little thickness (recommended)

A zero-thickness plane is hard to select and only visible from one side. Add a thin
solid without adding faces:

1. **Object Mode** (**Tab**). Go to **Modifier Properties** (wrench icon).
2. **Add Modifier → Generate → Solidify**. Set **Thickness ≈ 0.1 m**.
3. Leave **Material Offset = 0** so the top, bottom, and rim of each cell keep that
   cell's material — SL still sees **8 faces** (it counts material slots, not
   polygons).
4. **Apply** the modifier (Ctrl+A on the modifier, or the dropdown → *Apply*).

*(Skip this if you'd rather keep a flat plane — the strip still works; the
positioner sets its scale either way.)*

## 8. Export to glTF (.glb)

1. Select the strip (**Object Mode**, click it).
2. **File → Export → glTF 2.0 (.glb/.gltf)**.
3. In the export options (right panel):
   - **Format: glTF Binary (.glb)** — SL recommends `.glb`.
   - **Include → Selected Objects** (on).
   - **Data → Mesh:** keep **UVs** and **Normals** on (defaults).
   - Modifiers were already applied in step 7, so nothing else is needed.
4. Name it `GoL_Strip.glb` and export.

*(On Blender ≤ 4.5 LTS you can still export Collada `.dae` instead — SL accepts
both — or add a third-party DAE add-on on 5.0+. The glb path below is the simplest.)*

## 9. Upload to Second Life

1. In the SL viewer: **Build → Upload → Mesh Model…**, pick `GoL_Strip.glb`. (Mesh
   upload costs a small L$ fee.)
2. In the uploader:
   - **Level of Detail:** the defaults are fine for a flat strip.
   - **Physics:** the strip is thin, so SL warns *"one or more dimensions is less
     than 0.5m, only hull-based (analyzed) physics shapes will work correctly."*
     That's expected. For **"pick a physics model"** choose **Bounding Box** — the
     strip is a flat slab, so its bounding box *is* the shape: one cheap box hull,
     no Analyze needed. (If Bounding Box isn't listed, pick **Lowest** then click
     **Analyze**.) After rezzing you can also confirm **Edit → Features → Physics
     Shape Type → Convex Hull**. Don't use raw **Prim** physics on something this
     thin. (The board's avatar detection is position-based, not collision-based, so
     physics only affects standing on it.)
   - **Materials:** the glTF importer keeps your **8 material slots as 8 faces**
     (SL caps a sub-mesh at 8 materials — exactly our budget) and imports their
     base colors as PBR materials. The board later clears those to legacy and
     paints its own colors, so anything here is just for the face-order check.
     We're also far under the 65,535-vertex/sub-mesh cap.
3. **Calculate weights & fee**, then **Upload**. The mesh appears in your inventory.

## 10. Verify face order, then wire it up

1. Rez the uploaded mesh. Your per-cell colors show on it, so just **look**: the
   colors should run in your chosen order **along +X**, with `cell_0` at the −X end
   rising to `cell_7` at +X. (To double-check a face's number, open **Edit →
   Texture tab → tick "Select Face"** and click a cell.) If the order is **reversed
   or shuffled**, don't re-model — edit `FACE_ORDER` in `gol_board_controller.lsl`
   to match, per [MESH.md](MESH.md#if-the-uploads-faces-come-out-in-a-different-order).
2. Once the order checks out (optionally recolor all 8 materials to a dark base),
   continue with **[MESH.md → Turning it into the GoL Strip object](MESH.md)** and
   then **[SETUP.md](SETUP.md)** to build the board.

---

### Quick reference

| Spec | Value |
|---|---|
| Shape | flat strip, 8 coplanar 2 × 2 m squares in a row |
| Dimensions | 16 m (X) × 2 m (Y), ~0.1 m Z |
| Origin | geometric center |
| Faces | 8 material slots `cell_0…cell_7`, assigned −X → +X |
| Normals | up (+Z) |
| UVs | any unwrap (required, not visible) |
| Export | glTF Binary `.glb` (modifiers applied; UVs + normals on) |
