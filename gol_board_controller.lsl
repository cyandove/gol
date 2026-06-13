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
//   Classic - live cells solid green.
//   Dance   - age heatmap, warm: white newborn -> yellow -> orange ->
//             magenta -> steady deep blue.
//   Neon    - age heatmap, neon-sign palette with a brighter glow: cyan
//             newborn -> magenta -> lime -> violet -> steady orange.
// Dance and Neon share the same mechanic: cells are tinted by how many
// generations they have survived, so stable structures glow a constant
// color while churn sparkles. Ages are tracked per cell in gAgeStr and
// maintained in every scheme.
//
// Self-assembly: put this script in a single tile prim along with a
// copy of that same tile (object named "GoL Tile") containing the
// gol_tile_positioner script. Touch -> Build. The root rezzes all
// other tiles, they teleport into place with llSetRegionPos, and the
// root links them (about 1 second per tile, one-time cost).
//
// Resizing: once built, the whole linkset may be stretched larger or
// smaller in-world. The prim count never changes; all runtime geometry
// (avatar detection, cell<->link mapping) reads the live llGetScale(),
// so cells stay aligned at any size.
//
// CHANNEL MAP (inlined literals):
//   -77001       assembly: tile HELLO/INPLACE, root CFG
//   gDialogChan  menus and textboxes, derived from prim key
// Version: 0.0.6

// -- Configuration ------------------------------------------
integer COLS = 15;     // board is COLS x COLS tiles (225 prims, under the 256 link cap)
float   CELL = 2.0;    // BUILD-TIME tile size; must match the GoL Tile prim. After
                       // assembly the board may be freely resized in-world: all
                       // runtime geometry reads the live llGetScale() instead.
integer MAXAGE = 8;    // cap on tracked cell age (fits one hex nibble; 8+ = oldest color)

// -- Runtime state ------------------------------------------
integer gBuilt = FALSE;
integer gMode  = 0;        // 0 = PAINT, 1 = LIFE, 2 = DRAW
float   gGPM   = 0.0;      // generations per minute, 0 = paused
float   gLastGen = 0.0;    // llGetTime() of last generation (DRAW mode gating)
list    gRows;             // live-cell bitfield, one integer per row
list    gLinkMap;          // cell index (y*COLS+x) -> link number
integer gDialogChan;
integer gTouchedCell = -1;
integer gAwait = 0;        // 1 = awaiting speed textbox, 2 = awaiting load textbox
key     gAwaitKey = NULL_KEY;
integer gPublic = FALSE;   // TRUE = visitors get the full menu too
integer gTheme = 0;        // color scheme: 0 = Classic (green), 1 = Dance, 2 = Neon (age heatmaps)
string  gAgeStr = "";      // per-cell age (generations survived) as hex nibbles, len COLS*COLS

// -- Assembly state -----------------------------------------
integer gAssembling = FALSE;
integer gAsmListen;
integer gPlaced = 0;
list    gSeen;             // 8-int bitfield of which tile indices reported in
list    gTileKeys;         // keys of placed tiles

// -- Helpers ------------------------------------------------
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
                    integer link = llList2Integer(gLinkMap, y * COLS + x);
                    if ((w >> x) & 1) {
                        params += [PRIM_LINK_TARGET, link,
                            PRIM_COLOR, ALL_SIDES, <0.1, 1.0, 0.3>, 1.0,
                            PRIM_GLOW, ALL_SIDES, 0.15];
                    } else {
                        params += [PRIM_LINK_TARGET, link,
                            PRIM_COLOR, ALL_SIDES, <0.08, 0.08, 0.10>, 1.0,
                            PRIM_GLOW, ALL_SIDES, 0.0];
                    }
                    if (++count >= 28) {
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

// Palette for the current age-based scheme (gTheme 1 = Dance, 2 = Neon).
vector bucketColor(integer b) {
    if (gTheme == 2) {
        // Neon Lights
        if (b == 0) return <0.0, 1.0, 1.0>;     // electric cyan (newborn)
        if (b == 1) return <1.0, 0.0, 0.85>;    // hot magenta
        if (b == 2) return <0.55, 1.0, 0.0>;    // neon lime
        if (b == 3) return <0.6, 0.0, 1.0>;     // electric violet
        return <1.0, 0.35, 0.0>;                // vivid orange (steady)
    }
    // Dance (warm -> deep blue)
    if (b == 0) return <1.0, 1.0, 1.0>;     // white
    if (b == 1) return <1.0, 0.92, 0.15>;   // yellow
    if (b == 2) return <1.0, 0.45, 0.05>;   // orange
    if (b == 3) return <1.0, 0.10, 0.65>;   // magenta
    return <0.10, 0.25, 1.0>;               // deep blue
}

// Glow for a live cell under the current age-based scheme.
float aliveGlow() {
    if (gTheme == 2) return 0.35;   // Neon: stronger glow
    return 0.2;                     // Dance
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
                integer link = llList2Integer(gLinkMap, cell);
                if (newB == -1) {
                    params += [PRIM_LINK_TARGET, link,
                        PRIM_COLOR, ALL_SIDES, <0.08, 0.08, 0.10>, 1.0,
                        PRIM_GLOW, ALL_SIDES, 0.0];
                } else {
                    params += [PRIM_LINK_TARGET, link,
                        PRIM_COLOR, ALL_SIDES, bucketColor(newB), 1.0,
                        PRIM_GLOW, ALL_SIDES, aliveGlow()];
                }
                if (++count >= 28) {
                    llSetLinkPrimitiveParamsFast(0, params);
                    params = [];
                    count = 0;
                }
            }
        }
    }
    if (count) llSetLinkPrimitiveParamsFast(0, params);
}

// Apply a new board state: update ages, render the change under the current
// color theme, and store the result. All board mutators go through here.
commitRows(list newRows, integer isGen) {
    string newAges = updateAges(newRows, isGen);
    if (gTheme) renderDance(gRows, gAgeStr, newRows, newAges);
    else        renderDiff(gRows, newRows);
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
            } else if (gTheme) {
                col = bucketColor(ageBucket(ageOf(cell)));
                glow = aliveGlow();
            } else {
                col = <0.1, 1.0, 0.3>;
                glow = 0.15;
            }
            params += [PRIM_LINK_TARGET, llList2Integer(gLinkMap, cell),
                PRIM_COLOR, ALL_SIDES, col, 1.0,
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
    if (gMode == 2) {
        gLastGen = llGetTime();            // restart the generation clock
        llSetTimerEvent(0.2);              // DRAW: fast paint tick; generations gated by Speed
        return;
    }
    if (gGPM <= 0.0) {
        llSetTimerEvent(0.0);              // paused (PAINT/LIFE)
        return;
    }
    float t = 60.0 / gGPM;
    if (t < 0.5) t = 0.5;                  // cap at 120 gen/min for sanity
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
    llOwnerSay("Board ready. PAINT mode: walk on tiles or touch them to set cells. Generations run when Speed > 0. Owner-touch any tile for the menu.");
}

buildLinkMap() {
    gLinkMap = [];
    integer total = COLS * COLS;
    integer i;
    for (i = 0; i < total; i++) gLinkMap += [1];   // default to root (cell 0)
    vector scale = llGetScale();                   // child offsets scale with the linkset
    integer prims = llGetNumberOfPrims();
    integer link;
    for (link = 2; link <= prims; link++) {
        vector local = llList2Vector(llGetLinkPrimitiveParams(link, [PRIM_POS_LOCAL]), 0);
        integer gx = llRound(local.x / scale.x);
        integer gy = llRound(local.y / scale.y);
        if (gx >= 0 && gy >= 0 && gx < COLS && gy < COLS) {
            integer idx = gy * COLS + gx;
            gLinkMap = llListReplaceList(gLinkMap, [link], idx, idx);
        }
    }
}

startBuild() {
    if (llGetInventoryType("GoL Tile") != INVENTORY_OBJECT) {
        llOwnerSay("Missing object 'GoL Tile' in my inventory. Add a copy of this tile (with the positioner script inside) named exactly: GoL Tile");
        return;
    }
    gAssembling = TRUE;
    gPlaced = 0;
    gTileKeys = [];
    gSeen = [0, 0, 0, 0, 0, 0, 0, 0];
    gAsmListen = llListen(-77001, "", NULL_KEY, "");
    integer total = COLS * COLS;
    llOwnerSay("Rezzing " + (string)(total - 1) + " tiles...");
    integer i;
    for (i = 1; i < total; i++) {
        // rez above the root in a loose stack; tiles teleport themselves into place
        vector p = llGetPos() + <0.0, 0.0, 2.0 + (float)(i % 20) * 0.15>;
        llRezObject("GoL Tile", p, ZERO_VECTOR, llGetRot(), i);
    }
    llOwnerSay("Tiles rezzed. Waiting for them to take position...");
}

linkAll() {
    llOwnerSay("Linking tiles. SL forces ~1 second per link, so this takes a few minutes. One-time cost.");
    integer n = llGetListLength(gTileKeys);
    integer i;
    for (i = 0; i < n; i++) {
        llCreateLink(llList2Key(gTileKeys, i), TRUE);
        if ((i + 1) % 25 == 0) llOwnerSay("Linked " + (string)(i + 1) + " / " + (string)n);
    }
    gTileKeys = [];
    llListenRemove(gAsmListen);
    gAssembling = FALSE;
    buildLinkMap();
    initBoard();
}

showMenu(key av) {
    string mode = "PAINT";
    if (gMode == 1) mode = "LIFE";
    else if (gMode == 2) mode = "DRAW";
    string pub = "OFF";
    if (gPublic) pub = "ON";
    string colors = "Classic";
    if (gTheme == 1) colors = "Dance";
    else if (gTheme == 2) colors = "Neon";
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
    }

    touch_start(integer num) {
        key av = llDetectedKey(0);
        if (!gBuilt) {
            if (av != llGetOwner()) return;
            if (gAssembling) {
                llOwnerSay("Assembly in progress (" + (string)gPlaced + " tiles placed).");
                return;
            }
            llDialog(av, "Build the " + (string)COLS + "x" + (string)COLS + " board?", ["Build", "Cancel"], gDialogChan);
            return;
        }
        integer link = llDetectedLinkNumber(0);
        integer cell = llListFindList(gLinkMap, [link]);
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
        // -- assembly channel --
        if (ch == -77001) {
            list parts = llParseStringKeepNulls(msg, ["|"], []);
            string cmd = llList2String(parts, 0);
            integer idx = (integer)llList2String(parts, 1);
            if (idx < 1 || idx >= COLS * COLS) return;
            if (cmd == "HELLO") {
                llRegionSayTo(id, -77001, "CFG|" + (string)llGetPos() + "|"
                    + (string)llGetRot() + "|" + (string)CELL + "|" + (string)COLS);
            } else if (cmd == "INPLACE") {
                integer w = idx / 32;
                integer b = idx % 32;
                integer word = llList2Integer(gSeen, w);
                if ((word >> b) & 1) return;   // duplicate report
                gSeen = llListReplaceList(gSeen, [word | (1 << b)], w, w);
                gTileKeys += [id];
                gPlaced++;
                if (gPlaced == COLS * COLS - 1) {
                    llOwnerSay("All tiles in place. Requesting link permission...");
                    llRequestPermissions(llGetOwner(), PERMISSION_CHANGE_LINKS);
                }
            }
            return;
        }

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
            if (id == llGetOwner() && !gBuilt && !gAssembling) startBuild();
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
            gTheme = (gTheme + 1) % 3;
            renderAll();
            if (gTheme == 1) llRegionSayTo(id, 0, "Dance floor colors ON: cells tinted by age (white newborn, fading through yellow/orange/magenta to steady deep blue for survivors).");
            else if (gTheme == 2) llRegionSayTo(id, 0, "Neon Lights colors ON: cells tinted by age (cyan newborn -> magenta -> lime -> violet -> steady orange) with a brighter glow.");
            else llRegionSayTo(id, 0, "Classic colors ON (solid green).");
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

    run_time_permissions(integer perm) {
        if (perm & PERMISSION_CHANGE_LINKS) linkAll();
    }

    timer() {
        if (!gBuilt) return;
        if (gMode == 2) {
            paintTick();                   // continuous walk-painting every tick
            if (gGPM > 0.0) {              // and step generations at the Speed rate
                float interval = 60.0 / gGPM;
                if (interval < 0.5) interval = 0.5;
                if (llGetTime() - gLastGen >= interval) {
                    gLastGen = llGetTime();
                    stepGeneration();
                }
            }
        } else {
            stepGeneration();
        }
    }
}
