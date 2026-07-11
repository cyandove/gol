// -- GoL Board Controller -----------------------------------
// Conway-style Game of Life board for Second Life.
//
// All three modes run generations whenever Speed > 0 (B3/S23); they differ
// in how avatars above the board affect cells, and DRAW additionally paints
// continuously between generations.
// PAINT mode: a cell with an avatar standing on it is forced alive each
//             generation; touching a tile toggles it (non-owners toggle
//             directly by touch).
// LIFE mode:  avatars count as live neighbors. Each cell counts its
//             8 board neighbors plus binary avatar presence in the
//             3x3 column above it (incl. directly overhead), then
//             applies B3/S23 to the combined count.
// DRAW mode:  same step semantics as PAINT (avatars keep their cell alive),
//             but a fast fixed timer also paints cells alive under any
//             avatar between generations, leaving a continuous trail.
//             Generations still run at the Speed rate; with Speed 0 it is a
//             pure drawing canvas. Non-owner touch paints a cell alive.
//
// COLOR SCHEMES (independent of mode, cycled from the menu):
//   Classic - live cells solid green (built in).
//   <palettes> - age heatmaps: cells are tinted by how many generations they
//             have survived, so stable structures glow a constant color while
//             churn sparkles. Ages are tracked per cell in gAgeStr.
// The heatmap palettes are loaded from an optional notecard named in
// PALETTE_NC ("GoL Palettes"), one theme per line:
//   Name = <r,g,b> ; <r,g,b> ; <r,g,b> ; <r,g,b> ; <r,g,b> | glow
// (5 colors newborn->oldest, optional trailing "| glow"). The notecard is
// read at load and re-read on CHANGED_INVENTORY. With no notecard, two
// built-in palettes (Dance, Neon) are used.
//   Rainbow - a built-in scheme (always last in the cycle) that ignores age:
//             live cells take a diagonal rainbow band (red->violet) that scrolls
//             on its own timer, independent of Speed (it flows even while
//             paused). Dead cells are dark as usual.
//
// A faint checkerboard (GRID_SHADE) dims odd cells slightly in every scheme so
// adjacent same-color cells stay distinct; set GRID_SHADE = 1.0 to disable.
//
// Self-assembly: put this script in a single tile prim along with the
// gol_assembler script and a copy of that same tile (object named "GoL Tile")
// containing the gol_tile_positioner script. Touch -> Build. The assembler
// rezzes all other tiles, they teleport into place with llSetRegionPos, and the
// assembler links them (about 1 second per tile, one-time cost), then hands the
// finished linkset back to this controller. Assembly lives in its own script so
// this controller keeps its full 64 KB for the running board.
//
// Resizing: once built, the whole linkset may be stretched larger or
// smaller in-world. The prim count never changes; all runtime geometry
// (avatar detection, cell<->link mapping) reads the live llGetScale(),
// so cells stay aligned at any size.
//
// CHANNEL / MESSAGE MAP (inlined literals):
//   gDialogChan  menus and textboxes, derived from prim key
//   link 201     controller -> assembler: BUILD
//   link 202     assembler -> controller: BUILT (linking done; derive map + start)
//   link 203     assembler -> controller: ABORT (assembly could not start)
// Version: 0.0.12audio

// -- Configuration ------------------------------------------
integer COLS = 15;     // board is COLS x COLS tiles (225 prims, under the 256 link cap)
                       // BUILD-TIME tile size lives in gol_assembler (CELL); after
                       // assembly the board may be freely resized in-world, since all
                       // runtime geometry here reads the live llGetScale() instead.
integer MAXAGE = 8;    // cap on tracked cell age (fits one hex nibble; 8+ = oldest color)
string  PALETTE_NC = "GoL Palettes";   // optional notecard of age-heatmap color schemes
float   GRID_SHADE = 0.78;   // odd cells dimmed by this so neighbors stay distinct (1.0 = off)
float   ANIM_DT = 0.2;       // base timer tick when something needs continuous motion
float   RAINBOW_DT = 0.35;   // Rainbow scheme: seconds between diagonal scroll steps
float   RAINBOW_GLOW = 0.2;  // glow of live cells in the Rainbow scheme
float   RAINBOW_HUE = 0.8;   // hue span across the diagonal: red(0) -> violet(0.8)

// -- Sonification (Audioscape) ------------------------------
// Every generation, each COLUMN that gained a birth rings that column's note
// of an ordered scale pool in the Audioscape sound_bank (root prim). A glider
// sweeping across the board becomes an arpeggio. One note per column (not per
// cell) keeps us well under the ~64-deep link-message queue.
//   Requires sound_bank.lsl + a "Sound Bank" notecard in the ROOT prim, with a
//   `SCALE_POOL` pool of notes listed in pitch order. No sound bank present =>
//   the link messages are simply unheard; nothing breaks. Set SOUND_ON = FALSE
//   to silence without removing the bank.
integer SOUND_ON   = TRUE;
integer LM_SOUND   = 5001;      // controller -> sound_bank : "<key>[|<vol>]"
string  SCALE_POOL = "penta";   // ordered pool in the notecard (pentatonic = always consonant)

// -- Runtime state ------------------------------------------
integer gBuilt = FALSE;
integer gMode  = 0;        // 0 = PAINT, 1 = LIFE, 2 = DRAW
float   gGPM   = 0.0;      // generations per minute, 0 = paused
float   gLastGen = 0.0;    // llGetTime() of last generation (DRAW mode gating)
list    gRows;             // live-cell bitfield, one integer per row
string  gLinkStr;          // cell index (y*COLS+x) -> link number, packed as 2 hex
                           // chars per cell (a string is far cheaper than a 225-int
                           // list; keeps headroom under the 64 KB ceiling)
integer gDialogChan;
integer gTouchedCell = -1;
integer gAwait = 0;        // 1 = awaiting speed textbox, 2 = awaiting load textbox
key     gAwaitKey = NULL_KEY;
integer gPublic = FALSE;   // TRUE = visitors get the full menu too
integer gTheme = 0;        // color scheme: 0 = Classic; 1..N = age palettes; N+1 = Rainbow
string  gAgeStr = "";      // per-cell age (generations survived) as hex nibbles, len COLS*COLS
integer gRainbowOffset = 0; // Rainbow scheme: current diagonal scroll position
float   gLastScroll = 0.0;  // llGetTime() of the last Rainbow scroll step

// Age-heatmap palettes (gTheme 1..N), loaded from the PALETTE_NC notecard or
// from built-in defaults. Parallel lists: each theme is a name, a glow, and 5
// colors (newborn -> oldest) flattened into gPalColors at offset (theme-1)*5.
list    gPalNames;         // theme names, in cycle order
list    gPalColors;        // 5 vectors per theme, flattened
list    gPalGlow;          // one glow float per theme
// Notecard read state (async via dataserver):
key     gNcQuery = NULL_KEY;
integer gNcLine = 0;
list    gTmpNames;         // accumulators during a read, swapped in at EOF
list    gTmpColors;
list    gTmpGlow;

// -- Assembly state -----------------------------------------
// The one-time rez/teleport/link sequence lives in the gol_assembler script
// (same root prim) to keep this script's memory free. We only track whether a
// build is currently in flight so touches during assembly are ignored.
integer gBuilding = FALSE;

// -- Helpers ------------------------------------------------
// Two-hex encoding of a link number (1..225 fits in a byte) for gLinkStr.
string hex2(integer v) {
    string H = "0123456789ABCDEF";
    return llGetSubString(H, (v >> 4) & 15, (v >> 4) & 15)
         + llGetSubString(H, v & 15, v & 15);
}
// Forward map: cell index -> link number.
integer cellLink(integer cell) {
    return (integer)("0x" + llGetSubString(gLinkStr, cell << 1, (cell << 1) + 1));
}
// Reverse map: link number -> cell index (linear scan; only used on touch).
integer linkCell(integer link) {
    integer total = COLS * COLS;
    integer c;
    for (c = 0; c < total; c++) {
        if (cellLink(c) == link) return c;
    }
    return -1;
}

integer cellAt(list rows, integer x, integer y) {
    if (x < 0 || y < 0 || x >= COLS || y >= COLS) return 0;
    return (llList2Integer(rows, y) >> x) & 1;
}

integer countArea(list rows, integer x, integer y, integer includeCenter) {
    integer n = 0;
    integer dx;
    integer dy;
    for (dy = -1; dy <= 1; dy++) {
        for (dx = -1; dx <= 1; dx++) {
            if (dx || dy || includeCenter) n += cellAt(rows, x + dx, y + dy);
        }
    }
    return n;
}

// Binary avatar occupancy per cell, as a rows bitfield. Geometry is derived
// from the root prim's LIVE scale, so detection stays correct after the
// owner resizes the linkset in-world (tile size = spacing = llGetScale()).
list avatarRows() {
    list rows = [];
    integer i;
    for (i = 0; i < COLS; i++) rows += [0];
    vector rootPos = llGetPos();
    rotation rootRot = llGetRot();
    vector scale = llGetScale();             // current tile size; tracks linkset resize
    float top = scale.z * 0.5;               // local z of the tile's top surface
    list avs = llGetAgentList(AGENT_LIST_REGION, []);
    integer n = llGetListLength(avs);
    for (i = 0; i < n; i++) {
        list det = llGetObjectDetails(llList2Key(avs, i), [OBJECT_POS]);
        vector local = (llList2Vector(det, 0) - rootPos) / rootRot;
        // accept avatars standing on or just above the surface, scaled to thickness
        if (local.z > top - 0.5 && local.z < top + 3.0) {
            integer gx = llRound(local.x / scale.x);
            integer gy = llRound(local.y / scale.y);
            if (gx >= 0 && gy >= 0 && gx < COLS && gy < COLS) {
                integer row = llList2Integer(rows, gy) | (1 << gx);
                rows = llListReplaceList(rows, [row], gy, gy);
            }
        }
    }
    return rows;
}

// Subtle per-cell brightness alternation (checkerboard) so adjacent
// same-color cells stay visually distinct and the empty board shows a faint
// grid. Odd (x+y) cells are dimmed by GRID_SHADE.
vector gridShade(vector col, integer x, integer y) {
    if ((x + y) & 1) return col * GRID_SHADE;
    return col;
}

// Update only the cells that changed, in chunked fast calls.
renderDiff(list oldRows, list newRows) {
    list params = [];
    integer count = 0;
    integer x;
    integer y;
    for (y = 0; y < COLS; y++) {
        integer o = llList2Integer(oldRows, y);
        integer w = llList2Integer(newRows, y);
        integer diff = o ^ w;
        if (diff) {
            for (x = 0; x < COLS; x++) {
                if ((diff >> x) & 1) {
                    integer link = cellLink(y * COLS + x);
                    if ((w >> x) & 1) {
                        params += [PRIM_LINK_TARGET, link,
                            PRIM_COLOR, ALL_SIDES, gridShade(<0.1, 1.0, 0.3>, x, y), 1.0,
                            PRIM_GLOW, ALL_SIDES, 0.15];
                    } else {
                        params += [PRIM_LINK_TARGET, link,
                            PRIM_COLOR, ALL_SIDES, gridShade(<0.08, 0.08, 0.10>, x, y), 1.0,
                            PRIM_GLOW, ALL_SIDES, 0.0];
                    }
                    if (++count >= 16) {
                        llSetLinkPrimitiveParamsFast(0, params);
                        params = [];
                        count = 0;
                    }
                }
            }
        }
    }
    if (count) llSetLinkPrimitiveParamsFast(0, params);
}

// -- Dance theme (age heatmap) ------------------------------
// Read the stored age (generations survived) of one cell.
integer ageOf(integer cell) {
    if (llStringLength(gAgeStr) != COLS * COLS) return 0;
    return (integer)("0x" + llGetSubString(gAgeStr, cell, cell));
}

// Map an age to a color bucket so cells only repaint when their band changes.
integer ageBucket(integer age) {
    if (age <= 1) return 0;   // newborn  -> white
    if (age == 2) return 1;   // +1 gen   -> yellow
    if (age <= 4) return 2;   // +2-3 gen -> orange
    if (age <= 7) return 3;   // +4-6 gen -> magenta
    return 4;                 // +7 gens  -> deep blue (steady)
}

// Color for age-bucket b under the current age-heatmap palette (gTheme >= 1).
vector bucketColor(integer b) {
    return llList2Vector(gPalColors, (gTheme - 1) * 5 + b);
}

// Glow for a live cell under the current age-heatmap palette.
float aliveGlow() {
    return llList2Float(gPalGlow, gTheme - 1);
}

// Selectable schemes: Classic (0), the loaded palettes (1..N), and Rainbow (N+1).
integer themeCount() {
    return 2 + llGetListLength(gPalNames);
}
integer rainbowIndex() {
    return 1 + llGetListLength(gPalNames);
}
integer isRainbow() {
    return gTheme == rainbowIndex();
}

// Built-in palettes, used when no GoL Palettes notecard is present.
useDefaultPalettes() {
    gPalNames = ["Dance", "Neon"];
    gPalColors = [
        // Dance: white -> yellow -> orange -> magenta -> deep blue
        <1.0,1.0,1.0>, <1.0,0.92,0.15>, <1.0,0.45,0.05>, <1.0,0.10,0.65>, <0.10,0.25,1.0>,
        // Neon: cyan -> magenta -> lime -> violet -> orange
        <0.0,1.0,1.0>, <1.0,0.0,0.85>, <0.55,1.0,0.0>, <0.6,0.0,1.0>, <1.0,0.35,0.0>
    ];
    gPalGlow = [0.2, 0.35];
}

// Parse one notecard line into a palette and append to the temp accumulators.
// Format:  Name = <r,g,b> ; <r,g,b> ; <r,g,b> ; <r,g,b> ; <r,g,b> | glow
parsePaletteLine(string line) {
    line = llStringTrim(line, STRING_TRIM);
    if (line == "" || llGetSubString(line, 0, 0) == "#") return;
    integer eq = llSubStringIndex(line, "=");
    if (eq == -1) return;
    string name = llStringTrim(llGetSubString(line, 0, eq - 1), STRING_TRIM);
    string rest = llStringTrim(llGetSubString(line, eq + 1, -1), STRING_TRIM);
    if (name == "") return;
    float glow = 0.2;
    integer bar = llSubStringIndex(rest, "|");
    if (bar != -1) {
        glow = (float)llStringTrim(llGetSubString(rest, bar + 1, -1), STRING_TRIM);
        rest = llStringTrim(llGetSubString(rest, 0, bar - 1), STRING_TRIM);
    }
    list cols = llParseString2List(rest, [";"], []);
    if (llGetListLength(cols) < 5) return;   // need all 5 buckets
    gTmpNames += [name];
    integer i;
    for (i = 0; i < 5; i++) gTmpColors += [(vector)llStringTrim(llList2String(cols, i), STRING_TRIM)];
    gTmpGlow += [glow];
}

// Load palettes. With no notecard, use built-in defaults. With a notecard,
// keep the current palettes live and kick off an async read that swaps in the
// new set at EOF (so re-reads never leave the selected theme out of range).
loadPalettes() {
    if (llGetListLength(gPalNames) == 0) useDefaultPalettes();   // ensure a valid set exists
    if (llGetInventoryType(PALETTE_NC) != INVENTORY_NOTECARD) {
        useDefaultPalettes();
        if (gTheme >= themeCount()) gTheme = 0;
        return;
    }
    gTmpNames = [];
    gTmpColors = [];
    gTmpGlow = [];
    gNcLine = 0;
    gNcQuery = llGetNotecardLine(PALETTE_NC, gNcLine);
}

// Recompute per-cell ages for a new board state. isGen TRUE = a generation
// step (survivors age by one); FALSE = a direct edit (new cells start newborn,
// survivors keep their age). Returns the new age string.
string updateAges(list newRows, integer isGen) {
    string H = "0123456789ABCDEF";
    string out = "";
    integer x;
    integer y;
    for (y = 0; y < COLS; y++) {
        integer oldRow = llList2Integer(gRows, y);
        integer newRow = llList2Integer(newRows, y);
        for (x = 0; x < COLS; x++) {
            integer age = 0;
            if ((newRow >> x) & 1) {
                if (!((oldRow >> x) & 1)) age = 1;          // born this step
                else if (isGen) {
                    age = ageOf(y * COLS + x) + 1;          // survived a generation
                    if (age > MAXAGE) age = MAXAGE;
                } else {
                    age = ageOf(y * COLS + x);              // direct edit keeps age
                    if (age < 1) age = 1;
                }
            }
            out += llGetSubString(H, age, age);
        }
    }
    return out;
}

// Dance render: repaint only cells whose color bucket (or alive/dead) changed.
renderDance(list oldRows, string oldAges, list newRows, string newAges) {
    list params = [];
    integer count = 0;
    integer x;
    integer y;
    for (y = 0; y < COLS; y++) {
        integer o = llList2Integer(oldRows, y);
        integer w = llList2Integer(newRows, y);
        for (x = 0; x < COLS; x++) {
            integer cell = y * COLS + x;
            integer oldB = -1;
            if ((o >> x) & 1) oldB = ageBucket((integer)("0x" + llGetSubString(oldAges, cell, cell)));
            integer newB = -1;
            if ((w >> x) & 1) newB = ageBucket((integer)("0x" + llGetSubString(newAges, cell, cell)));
            if (oldB != newB) {
                integer link = cellLink(cell);
                if (newB == -1) {
                    params += [PRIM_LINK_TARGET, link,
                        PRIM_COLOR, ALL_SIDES, gridShade(<0.08, 0.08, 0.10>, x, y), 1.0,
                        PRIM_GLOW, ALL_SIDES, 0.0];
                } else {
                    params += [PRIM_LINK_TARGET, link,
                        PRIM_COLOR, ALL_SIDES, gridShade(bucketColor(newB), x, y), 1.0,
                        PRIM_GLOW, ALL_SIDES, aliveGlow()];
                }
                if (++count >= 16) {
                    llSetLinkPrimitiveParamsFast(0, params);
                    params = [];
                    count = 0;
                }
            }
        }
    }
    if (count) llSetLinkPrimitiveParamsFast(0, params);
}

// HSV with full saturation/value -> RGB, for hue h in [0,1).
vector hsv(float h) {
    float f = h * 6.0;
    integer i = (integer)f;
    f -= (float)i;
    i = i % 6;
    float q = 1.0 - f;
    if (i == 0) return <1.0, f, 0.0>;
    if (i == 1) return <q, 1.0, 0.0>;
    if (i == 2) return <0.0, 1.0, f>;
    if (i == 3) return <0.0, q, 1.0>;
    if (i == 4) return <f, 0.0, 1.0>;
    return <1.0, 0.0, q>;
}

// Color of a live cell in the Rainbow scheme: a diagonal hue band (red at one
// corner -> violet at the opposite) shifted by the scroll offset.
vector rainbowColor(integer x, integer y, integer offset) {
    integer D = 2 * COLS - 1;                          // number of diagonal bands
    integer m = (((x + y - offset) % D) + D) % D;      // band index, wrapped
    return hsv((float)m / (float)(D - 1) * RAINBOW_HUE);
}

// Rainbow render: live cells take their diagonal band color, dead cells go dark.
// Every live cell is repainted (its band shifts each scroll step); cells that
// stay dead are skipped.
renderRainbow(list oldRows, list newRows, integer offset) {
    list params = [];
    integer count = 0;
    integer x;
    integer y;
    for (y = 0; y < COLS; y++) {
        integer o = llList2Integer(oldRows, y);
        integer w = llList2Integer(newRows, y);
        for (x = 0; x < COLS; x++) {
            if (((w >> x) & 1) || ((o >> x) & 1)) {    // live now, or just died
                vector col;
                float glow;
                if ((w >> x) & 1) {
                    col = rainbowColor(x, y, offset);
                    glow = RAINBOW_GLOW;
                } else {
                    col = <0.08, 0.08, 0.10>;
                    glow = 0.0;
                }
                params += [PRIM_LINK_TARGET, cellLink(y * COLS + x),
                    PRIM_COLOR, ALL_SIDES, gridShade(col, x, y), 1.0,
                    PRIM_GLOW, ALL_SIDES, glow];
                if (++count >= 16) {
                    llSetLinkPrimitiveParamsFast(0, params);
                    params = [];
                    count = 0;
                }
            }
        }
    }
    if (count) llSetLinkPrimitiveParamsFast(0, params);
}

// Ring the scale note for every COLUMN that gained a live cell this generation.
// A birth is a cell dead in oldRows but alive in newRows; OR the per-row birth
// bits together to collapse to a column mask, then play each set column's note
// by index (@idx wraps modulo the pool length, so any COLS is safe).
sonifyBirths(list oldRows, list newRows) {
    integer births = 0;                 // column mask: bit x set = a birth in column x
    integer y;
    for (y = 0; y < COLS; y++)
        births = births | (llList2Integer(newRows, y) & ~llList2Integer(oldRows, y));
    if (births == 0) return;
    integer x;
    for (x = 0; x < COLS; x++)
        if (births & (1 << x))
            llMessageLinked(LINK_THIS, LM_SOUND,
                "@idx|" + SCALE_POOL + "|" + (string)x, NULL_KEY);
}

// Apply a new board state: update ages, render the change under the current
// color scheme, and store the result. All board mutators go through here.
commitRows(list newRows, integer isGen) {
    string newAges = updateAges(newRows, isGen);
    if (gTheme == 0)      renderDiff(gRows, newRows);
    else if (isRainbow()) renderRainbow(gRows, newRows, gRainbowOffset);
    else                  renderDance(gRows, gAgeStr, newRows, newAges);
    if (SOUND_ON && isGen) sonifyBirths(gRows, newRows);
    gRows = newRows;
    gAgeStr = newAges;
}

// Force every cell to repaint to match gRows under the current theme.
// Used on init and when the color scheme is toggled.
renderAll() {
    list params = [];
    integer count = 0;
    integer x;
    integer y;
    for (y = 0; y < COLS; y++) {
        integer w = llList2Integer(gRows, y);
        for (x = 0; x < COLS; x++) {
            integer cell = y * COLS + x;
            vector col;
            float glow;
            if (!((w >> x) & 1)) {
                col = <0.08, 0.08, 0.10>;
                glow = 0.0;
            } else if (gTheme == 0) {
                col = <0.1, 1.0, 0.3>;
                glow = 0.15;
            } else if (isRainbow()) {
                col = rainbowColor(x, y, gRainbowOffset);
                glow = RAINBOW_GLOW;
            } else {
                col = bucketColor(ageBucket(ageOf(cell)));
                glow = aliveGlow();
            }
            params += [PRIM_LINK_TARGET, cellLink(cell),
                PRIM_COLOR, ALL_SIDES, gridShade(col, x, y), 1.0,
                PRIM_GLOW, ALL_SIDES, glow];
            if (++count >= 28) {
                llSetLinkPrimitiveParamsFast(0, params);
                params = [];
                count = 0;
            }
        }
    }
    if (count) llSetLinkPrimitiveParamsFast(0, params);
}

// Advance one Conway generation (B3/S23). Avatars factor in by mode:
//   LIFE        - avatars count as live neighbors (3x3 column, incl. overhead).
//   PAINT/DRAW  - avatars are ignored by the rule, but any cell with an
//                 avatar standing on it is forced alive this generation.
stepGeneration() {
    list aRows = avatarRows();
    list newRows = [];
    integer x;
    integer y;
    for (y = 0; y < COLS; y++) {
        integer rowval = 0;
        for (x = 0; x < COLS; x++) {
            integer n = countArea(gRows, x, y, FALSE);
            if (gMode == 1) n += countArea(aRows, x, y, TRUE); // LIFE: avatars as neighbors
            integer alive;
            if (cellAt(gRows, x, y)) {
                alive = (n == 2 || n == 3);
            } else {
                alive = (n == 3);
            }
            // PAINT/DRAW: avatar standing on a cell keeps it alive
            if (gMode != 1 && cellAt(aRows, x, y)) alive = TRUE;
            if (alive) rowval = rowval | (1 << x);
        }
        newRows += [rowval];
    }
    commitRows(newRows, TRUE);
}

// DRAW mode paint pass: cells under avatars become alive. Runs every fast
// tick (independent of Speed) for a continuous trail; generations are
// stepped separately in the timer when Speed > 0.
paintTick() {
    list aRows = avatarRows();
    list newRows = [];
    integer dirty = FALSE;
    integer y;
    for (y = 0; y < COLS; y++) {
        integer old = llList2Integer(gRows, y);
        integer w = old | llList2Integer(aRows, y);
        newRows += [w];
        if (w != old) dirty = TRUE;
    }
    if (dirty) commitRows(newRows, FALSE);   // painted cells start newborn
}

toggleCell(integer cell) {
    integer y = cell / COLS;
    integer x = cell % COLS;
    integer row = llList2Integer(gRows, y) ^ (1 << x);
    list newRows = llListReplaceList(gRows, [row], y, y);
    commitRows(newRows, FALSE);
}

// Set a single cell alive (no toggle). Used by DRAW-mode touch.
setCellAlive(integer cell) {
    integer y = cell / COLS;
    integer x = cell % COLS;
    integer old = llList2Integer(gRows, y);
    integer row = old | (1 << x);
    if (row == old) return;
    list newRows = llListReplaceList(gRows, [row], y, y);
    commitRows(newRows, FALSE);
}

clearBoard() {
    list newRows = [];
    integer y;
    for (y = 0; y < COLS; y++) newRows += [0];
    commitRows(newRows, FALSE);
}

string hex4(integer v) {
    string H = "0123456789ABCDEF";
    string out = "";
    integer i;
    for (i = 12; i >= 0; i -= 4) {
        integer d = (v >> i) & 15;
        out += llGetSubString(H, d, d);
    }
    return out;
}

string saveBoard() {
    string out = "GOL1:";
    integer y;
    for (y = 0; y < COLS; y++) out += hex4(llList2Integer(gRows, y));
    return out;
}

loadBoard(string s, key who) {
    s = llStringTrim(s, STRING_TRIM);
    if (llGetSubString(s, 0, 4) != "GOL1:") {
        llRegionSayTo(who, 0, "Bad format. Expected a string starting with GOL1:");
        return;
    }
    string body = llGetSubString(s, 5, -1);
    if (llStringLength(body) != COLS * 4) {
        llRegionSayTo(who, 0, "Wrong length for a " + (string)COLS + "x" + (string)COLS + " board.");
        return;
    }
    list newRows = [];
    integer y;
    for (y = 0; y < COLS; y++) {
        newRows += [(integer)("0x" + llGetSubString(body, y * 4, y * 4 + 3))];
    }
    commitRows(newRows, FALSE);
    llRegionSayTo(who, 0, "Board loaded.");
}

applyTimer() {
    if (!gBuilt) {
        llSetTimerEvent(0.0);
        return;
    }
    if (gMode == 2 || isRainbow()) {       // DRAW painting and/or Rainbow scroll need
        gLastGen = llGetTime();            // a continuous fast tick; each feature is
        gLastScroll = llGetTime();         // gated by its own accumulator in timer()
        llSetTimerEvent(ANIM_DT);
        return;
    }
    if (gGPM <= 0.0) {
        llSetTimerEvent(0.0);              // paused, nothing animating
        return;
    }
    float t = 60.0 / gGPM;
    if (t < 0.25) t = 0.25;                // cap at 240 gen/min for sanity
    llSetTimerEvent(t);
}

initBoard() {
    gRows = [];
    gAgeStr = "";
    integer y;
    for (y = 0; y < COLS; y++) gRows += [0];
    integer cell;
    integer total = COLS * COLS;
    for (cell = 0; cell < total; cell++) gAgeStr += "0";   // all cells age 0 (dead)
    gBuilt = TRUE;
    gMode = 0;
    renderAll();
    applyTimer();
    llOwnerSay("Board ready (free memory: " + (string)llGetFreeMemory()
        + " bytes). PAINT mode: walk on tiles or touch them to set cells."
        + " Generations run when Speed > 0. Owner-touch any tile for the menu.");
}

buildLinkMap() {
    integer total = COLS * COLS;
    // Build into a transient string list, then dump to gLinkStr and free it. The
    // persistent map is the packed string, not a 225-int list.
    list tmp = [];
    integer i;
    for (i = 0; i < total; i++) tmp += ["01"];     // default to root (link 1)
    vector scale = llGetScale();                   // child offsets scale with the linkset
    integer prims = llGetNumberOfPrims();
    integer link;
    for (link = 2; link <= prims; link++) {
        vector local = llList2Vector(llGetLinkPrimitiveParams(link, [PRIM_POS_LOCAL]), 0);
        integer gx = llRound(local.x / scale.x);
        integer gy = llRound(local.y / scale.y);
        if (gx >= 0 && gy >= 0 && gx < COLS && gy < COLS) {
            integer idx = gy * COLS + gx;
            tmp = llListReplaceList(tmp, [hex2(link)], idx, idx);
        }
    }
    gLinkStr = llDumpList2String(tmp, "");
    tmp = [];
}

showMenu(key av) {
    string mode = "PAINT";
    if (gMode == 1) mode = "LIFE";
    else if (gMode == 2) mode = "DRAW";
    string pub = "OFF";
    if (gPublic) pub = "ON";
    string colors = "Classic";
    if (isRainbow()) colors = "Rainbow";
    else if (gTheme >= 1) colors = llList2String(gPalNames, gTheme - 1);
    string txt = "Game of Life\nMode: " + mode
        + "\nColors: " + colors
        + "\nSpeed: " + (string)gGPM + " gen/min (0 = paused)"
        + "\nTouched cell: " + (string)gTouchedCell
        + "\nPublic menu: " + pub;
    list buttons = ["Toggle Cell", "Mode", "Colors", "Step", "Speed...", "Reset", "Save", "Load"];
    if (av == llGetOwner()) buttons += ["Public Menu"];
    llDialog(av, txt, buttons, gDialogChan);
}

// -- States -------------------------------------------------
default {
    state_entry() {
        gDialogChan = -1 - (integer)("0x" + llGetSubString((string)llGetKey(), 0, 6));
        llListen(gDialogChan, "", NULL_KEY, "");
        loadPalettes();   // built-in defaults now, GoL Palettes notecard if present
        // Recovery: if we are already a fully linked board (e.g. after a
        // script reset), rebuild the link map instead of asking to build.
        if (llGetNumberOfPrims() == COLS * COLS) {
            buildLinkMap();
            initBoard();
        } else {
            llOwnerSay("Touch me to build the board.");
        }
    }

    changed(integer change) {
        if (change & CHANGED_OWNER) llResetScript();
        else if (change & CHANGED_INVENTORY) loadPalettes();   // re-read GoL Palettes
    }

    dataserver(key query, string data) {
        if (query != gNcQuery) return;
        if (data == EOF) {
            gNcQuery = NULL_KEY;
            if (llGetListLength(gTmpNames) > 0) {
                gPalNames = gTmpNames;
                gPalColors = gTmpColors;
                gPalGlow = gTmpGlow;
                llOwnerSay("Loaded color schemes: Classic, " + llDumpList2String(gPalNames, ", "));
            } else {
                useDefaultPalettes();   // notecard had no valid palettes
                llOwnerSay("GoL Palettes notecard had no valid palettes; using built-in Dance/Neon.");
            }
            gTmpNames = [];
            gTmpColors = [];
            gTmpGlow = [];
            if (gTheme >= themeCount()) gTheme = 0;   // selected palette may be gone
            if (gBuilt) {
                applyTimer();   // palette count shifted, so Rainbow's index moved
                renderAll();
            }
            return;
        }
        parsePaletteLine(data);
        gNcLine++;
        gNcQuery = llGetNotecardLine(PALETTE_NC, gNcLine);
    }

    touch_start(integer num) {
        key av = llDetectedKey(0);
        if (!gBuilt) {
            if (av != llGetOwner()) return;
            if (gBuilding) {
                llOwnerSay("Assembly in progress, please wait...");
                return;
            }
            llDialog(av, "Build the " + (string)COLS + "x" + (string)COLS + " board?", ["Build", "Cancel"], gDialogChan);
            return;
        }
        integer link = llDetectedLinkNumber(0);
        integer cell = linkCell(link);
        if (cell == -1) return;
        if (av != llGetOwner() && !gPublic) {
            // visitors paint by touch when menu is private
            if (gMode == 2) setCellAlive(cell);   // DRAW: paint only, no erase
            else toggleCell(cell);
            return;
        }
        gTouchedCell = cell;
        showMenu(av);
    }

    listen(integer ch, string name, key id, string msg) {
        // -- dialog channel --
        if (id != llGetOwner() && !gPublic) return;
        if (gAwait == 1 && id == gAwaitKey) {
            gAwait = 0;
            gGPM = (float)msg;
            if (gGPM < 0.0) gGPM = 0.0;
            applyTimer();
            if (gGPM <= 0.0) llRegionSayTo(id, 0, "Paused.");
            else llRegionSayTo(id, 0, "Speed set to " + (string)gGPM + " generations per minute.");
            return;
        }
        if (gAwait == 2 && id == gAwaitKey) {
            gAwait = 0;
            loadBoard(msg, id);
            return;
        }
        if (msg == "Build") {
            if (id == llGetOwner() && !gBuilt && !gBuilding) {
                gBuilding = TRUE;
                llMessageLinked(LINK_THIS, 201, "", NULL_KEY);   // assembler does the work
            }
        } else if (msg == "Toggle Cell") {
            if (gTouchedCell != -1) toggleCell(gTouchedCell);
        } else if (msg == "Step") {
            if (gBuilt) stepGeneration();
        } else if (msg == "Mode") {
            gMode = (gMode + 1) % 3;
            applyTimer();
            if (gMode == 1) llRegionSayTo(id, 0, "LIFE mode. Avatars count as neighbors. Generations run when Speed > 0.");
            else if (gMode == 2) llRegionSayTo(id, 0, "DRAW mode. Walk to paint continuously; generations also run when Speed > 0 (avatars keep their cell alive).");
            else llRegionSayTo(id, 0, "PAINT mode. Avatars keep their cell alive. Generations run when Speed > 0.");
        } else if (msg == "Colors") {
            gTheme = (gTheme + 1) % themeCount();
            applyTimer();   // Rainbow needs the animation tick; leaving it may stop it
            renderAll();
            if (gTheme == 0) llRegionSayTo(id, 0, "Classic colors ON (solid green).");
            else if (isRainbow()) llRegionSayTo(id, 0, "Rainbow colors ON: live cells follow a diagonal rainbow that scrolls on its own, even while paused.");
            else llRegionSayTo(id, 0, "Colors: " + llList2String(gPalNames, gTheme - 1) + " ON (age heatmap: cells tinted by generations survived).");
        } else if (msg == "Speed...") {
            gAwait = 1;
            gAwaitKey = id;
            llTextBox(id, "Generations per minute (0 = pause):", gDialogChan);
        } else if (msg == "Reset") {
            clearBoard();
            llRegionSayTo(id, 0, "Board cleared.");
        } else if (msg == "Save") {
            llRegionSayTo(id, 0, "Board state (copy this line):\n" + saveBoard());
        } else if (msg == "Load") {
            gAwait = 2;
            gAwaitKey = id;
            llTextBox(id, "Paste a saved board string (GOL1:...):", gDialogChan);
        } else if (msg == "Public Menu") {
            if (id == llGetOwner()) {
                gPublic = !gPublic;
                if (gPublic) llOwnerSay("Public menu ON. Anyone can use the full menu.");
                else llOwnerSay("Public menu OFF. Visitors toggle cells by touch only.");
            }
        }
    }

    link_message(integer sender, integer num, string str, key id) {
        if (num == 202) {            // assembler finished linking the tiles
            gBuilding = FALSE;
            buildLinkMap();          // derive cell -> link map from the live linkset
            initBoard();
        } else if (num == 203) {     // assembler aborted (e.g. no GoL Tile object)
            gBuilding = FALSE;
        }
    }

    timer() {
        if (!gBuilt) return;
        if (gMode != 2 && !isRainbow()) {
            stepGeneration();              // simple: one generation per timer tick
            return;
        }
        // Animated tick: each feature gated by its own accumulator.
        float now = llGetTime();
        if (gMode == 2) paintTick();       // DRAW: continuous walk-painting every tick
        if (gGPM > 0.0) {                  // step generations at the Speed rate
            float interval = 60.0 / gGPM;
            if (interval < 0.25) interval = 0.25;
            if (now - gLastGen >= interval) {
                gLastGen = now;
                stepGeneration();
            }
        }
        if (isRainbow()) {                 // scroll the diagonal rainbow on its own cadence
            if (now - gLastScroll >= RAINBOW_DT) {
                gLastScroll = now;
                gRainbowOffset = (gRainbowOffset + 1) % (2 * COLS - 1);
                renderRainbow(gRows, gRows, gRainbowOffset);
            }
        }
    }
}
