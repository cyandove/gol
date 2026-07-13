# Modeling the `GoL Strip` mesh in Blender

Step-by-step for building the 8-face strip mesh that [MESH.md](MESH.md) specifies,
then uploading it to Second Life. Written for **Blender 4.x**. No prior modeling
needed — the shape is just a flat strip cut into 8 squares.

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
2. **U → Unwrap**. Second Life refuses meshes with no UV map; a plain unwrap is
   enough (the script colors faces solidly, so UV layout doesn't matter visually).

## 6. Make 8 materials — one per cell, in +X order

This is the important step. Go to the **Material Properties** tab (the checkered
sphere icon).

1. Click **+ New** to add the first material. Rename it **`cell_0`**.
2. Click the **+** next to the slot list to add a slot, then **+ New** →
   **`cell_1`**. Repeat until you have **8 slots: `cell_0` … `cell_7`**, in that
   order top to bottom. (Slot order = SL face order, so keep them 0→7.)
3. Optionally give each a **distinct Base Color** for now (e.g. cell_0 red →
   cell_7 violet). The script overrides colors at runtime, but distinct colors let
   you **verify face order** after upload. You can flatten them to dark later.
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

## 8. Export to Collada (.dae)

1. Select the strip (**Object Mode**, click it).
2. **File → Export → Collada (.dae)**.
3. In the export options (left panel), enable **Selection Only** and **Apply
   Modifiers**. Name it `GoL_Strip.dae` and export.

## 9. Upload to Second Life

1. In the SL viewer: **Build → Upload → Model…** (or *Avatar/Me → Upload → Model*),
   pick `GoL_Strip.dae`. (Mesh upload costs a small L$ fee.)
2. In the uploader:
   - **Level of Detail:** the defaults are fine for a flat strip.
   - **Physics:** choose a cheap shape (e.g. **Lowest**, or a bounding box) — the
     strip only needs to be walk-on-able, and low physics keeps Land Impact down.
   - Leave **Include textures** unchecked (the script colors it).
3. **Calculate weights & fee**, then **Upload**. The mesh appears in your inventory.

## 10. Verify face order, then wire it up

1. Rez the uploaded mesh. If you gave the cells distinct colors, confirm they run
   in order **along +X** (cell_0 at the −X end). If they came out **reversed or
   shuffled**, don't re-model — just edit `FACE_ORDER` in
   `gol_board_controller.lsl` to match (e.g. reverse it), per
   [MESH.md](MESH.md#if-the-uploads-faces-come-out-in-a-different-order).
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
| Export | Collada `.dae`, apply modifiers |
