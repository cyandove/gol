// -- GoL Assembler ------------------------------------------
// One-time board assembly, split out of the board controller so that the
// controller keeps its full 64 KB for runtime (each LSL script gets its own
// memory budget). This script lives in the SAME root prim as
// gol_board_controller and does the heavy, run-once work: rez the tiles, wait
// for them to teleport into place, then link them all to the root. When done
// it tells the controller to derive its link map and start the board.
//
// After a build it goes idle (no listen, no timer) and just waits for the next
// BUILD request, so it costs the controller nothing at runtime.
//
// COLS and CELL MUST match the values in gol_board_controller.
//
// CHANNEL / MESSAGE MAP (inlined literals):
//   -77001   region chat: tile HELLO/INPLACE in, root CFG reply out
//   link 201 controller -> assembler: BUILD (start assembly)
//   link 202 assembler -> controller: BUILT (linking done, derive map + start)
//   link 203 assembler -> controller: ABORT (could not start, e.g. no tile)
// Version: 0.0.1

integer COLS = 15;     // must match gol_board_controller
float   CELL = 2.0;    // build-time tile size; must match gol_board_controller

// -- Assembly state -----------------------------------------
integer gAsmListen;
integer gPlaced = 0;
list    gSeen;             // 8-int bitfield of which tile indices reported in
list    gTileKeys;         // keys of placed tiles

startBuild() {
    if (llGetInventoryType("GoL Tile") != INVENTORY_OBJECT) {
        llOwnerSay("Missing object 'GoL Tile' in my inventory. Add a copy of this tile (with the positioner script inside) named exactly: GoL Tile");
        llMessageLinked(LINK_THIS, 203, "", NULL_KEY);   // tell controller to abort
        return;
    }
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
    }

    run_time_permissions(integer perm) {
        if (perm & PERMISSION_CHANGE_LINKS) linkAll();
    }
}
