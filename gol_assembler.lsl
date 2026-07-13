// -- GoL Assembler ------------------------------------------
// One-time board assembly, split out of the board controller so that the
// controller keeps its full 64 KB for runtime (each LSL script gets its own
// memory budget). This script lives in the SAME root prim as
// gol_board_controller and does the heavy, run-once work: rez the strips, wait
// for them to teleport into place, then link them all to the root. When done
// it tells the controller to derive its link map and start the board.
//
// The board is COLS x COLS cells rendered on STRIPS strip meshes, each carrying
// STRIP_W cells across STRIP_W faces (so STRIPS = COLS * COLS / STRIP_W prims,
// far below the 256 link cap). We rez STRIPS-1 copies of "GoL Strip"; the root
// prim is strip 0.
//
// After a build it goes idle (no listen, no timer) and just waits for the next
// BUILD request, so it costs the controller nothing at runtime.
//
// COLS, CELL and STRIP_W MUST match the values in gol_board_controller.
//
// CHANNEL / MESSAGE MAP (inlined literals):
//   -77001   region chat: strip HELLO/INPLACE in, root CFG reply out
//   link 201 controller -> assembler: BUILD (start assembly)
//   link 202 assembler -> controller: BUILT (linking done, derive map + start)
//   link 203 assembler -> controller: ABORT (could not start, e.g. no strip)
// Version: 0.1.1-mesh

integer COLS = 16;     // must match gol_board_controller
float   CELL = 2.0;    // build-time per-cell spacing; must match gol_board_controller
integer STRIP_W = 8;   // cells per strip mesh; must match gol_board_controller
integer STRIPS = 32;   // = COLS * COLS / STRIP_W : total strip prims (incl. root)

// -- Assembly state -----------------------------------------
integer gAsmListen;
integer gPlaced = 0;
list    gSeen;             // 8-int bitfield of which strip indices reported in
list    gStripKeys;        // keys of placed strips

startBuild() {
    if (llGetInventoryType("GoL Strip") != INVENTORY_OBJECT) {
        llOwnerSay("Missing object 'GoL Strip' in my inventory. Add a copy of the strip mesh (with the positioner script inside) named exactly: GoL Strip");
        llMessageLinked(LINK_THIS, 203, "", NULL_KEY);   // tell controller to abort
        return;
    }
    gPlaced = 0;
    gStripKeys = [];
    gSeen = [0, 0, 0, 0, 0, 0, 0, 0];
    gAsmListen = llListen(-77001, "", NULL_KEY, "");
    llOwnerSay("Rezzing " + (string)(STRIPS - 1) + " strips...");
    integer i;
    for (i = 1; i < STRIPS; i++) {
        // rez above the root in a loose stack; strips teleport themselves into place
        vector p = llGetPos() + <0.0, 0.0, 2.0 + (float)(i % 20) * 0.15>;
        llRezObject("GoL Strip", p, ZERO_VECTOR, llGetRot(), i);
    }
    llOwnerSay("Strips rezzed. Waiting for them to take position...");
}

linkAll() {
    llOwnerSay("Linking strips. SL forces ~1 second per link, so this takes about half a minute. One-time cost.");
    integer n = llGetListLength(gStripKeys);
    integer i;
    for (i = 0; i < n; i++) {
        llCreateLink(llList2Key(gStripKeys, i), TRUE);
        if ((i + 1) % 25 == 0) llOwnerSay("Linked " + (string)(i + 1) + " / " + (string)n);
    }
    gStripKeys = [];
    llListenRemove(gAsmListen);
    llMessageLinked(LINK_THIS, 202, "", NULL_KEY);   // controller derives map + starts
}

// -- States -------------------------------------------------
default {
    link_message(integer sender, integer num, string str, key id) {
        if (num == 201) startBuild();
    }

    listen(integer ch, string name, key id, string msg) {
        if (ch != -77001) return;
        list parts = llParseStringKeepNulls(msg, ["|"], []);
        string cmd = llList2String(parts, 0);
        integer idx = (integer)llList2String(parts, 1);
        if (idx < 1 || idx >= STRIPS) return;
        if (cmd == "HELLO") {
            llRegionSayTo(id, -77001, "CFG|" + (string)llGetPos() + "|"
                + (string)llGetRot() + "|" + (string)CELL + "|" + (string)COLS
                + "|" + (string)STRIP_W);
        } else if (cmd == "INPLACE") {
            integer w = idx / 32;
            integer b = idx % 32;
            integer word = llList2Integer(gSeen, w);
            if ((word >> b) & 1) return;   // duplicate report
            gSeen = llListReplaceList(gSeen, [word | (1 << b)], w, w);
            gStripKeys += [id];
            gPlaced++;
            if (gPlaced == STRIPS - 1) {
                llOwnerSay("All strips in place. Requesting link permission...");
                llRequestPermissions(llGetOwner(), PERMISSION_CHANGE_LINKS);
            }
        }
    }

    run_time_permissions(integer perm) {
        if (perm & PERMISSION_CHANGE_LINKS) linkAll();
    }
}
