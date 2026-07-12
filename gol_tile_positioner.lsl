// -- GoL Strip Positioner -----------------------------------
// Lives inside the "GoL Strip" mesh in the board's inventory.
// On rez it receives its STRIP index via start_param, announces
// itself, gets the board config from the controller, teleports to
// its strip slot with llSetRegionPos (no 10m limit, no move loop),
// then self-deletes once it has been linked into the board.
//
// A strip carries STRIP_W cells along local X; STRIPS_PER_ROW =
// COLS/STRIP_W strips tile each row. Strip index s -> row s/SPR,
// half s%SPR. The half's X offset from the root (which centers on
// its own STRIP_W cells) is (half * STRIP_W) cells.
//
// CHANNEL MAP (inlined literals):
//   -77001  assembly: HELLO/INPLACE out, CFG in
// Version: 0.1.0-mesh

integer gIdx = -1;
integer gDone = FALSE;   // TRUE once positioned

default {
    on_rez(integer param) {
        gIdx = param;
        gDone = FALSE;
        if (gIdx <= 0) return;   // rezzed by hand, not by the controller
        llListen(-77001, "", NULL_KEY, "");
        llRegionSay(-77001, "HELLO|" + (string)gIdx);
        llSetTimerEvent(5.0);    // retry in case messages were dropped
    }

    timer() {
        if (gIdx <= 0) {
            llSetTimerEvent(0.0);
            return;
        }
        if (!gDone) llRegionSay(-77001, "HELLO|" + (string)gIdx);
        else llRegionSay(-77001, "INPLACE|" + (string)gIdx);
    }

    listen(integer ch, string name, key id, string msg) {
        if (gDone) return;
        list parts = llParseStringKeepNulls(msg, ["|"], []);
        if (llList2String(parts, 0) != "CFG") return;
        vector origin  = (vector)llList2String(parts, 1);
        rotation rot   = (rotation)llList2String(parts, 2);
        float cell     = (float)llList2String(parts, 3);
        integer cols   = (integer)llList2String(parts, 4);
        integer stripW = (integer)llList2String(parts, 5);
        if (cols <= 0 || stripW <= 0) return;
        integer spr = cols / stripW;          // strips per row
        integer half = gIdx % spr;            // which STRIP_W-wide half of the row
        integer gy   = gIdx / spr;            // which row
        // Size the strip to match the board's per-cell spacing, so geometry is
        // correct even if the mesh uploaded at a different scale (keep its Z).
        vector cur = llGetScale();
        llSetScale(<(float)stripW * cell, cell, cur.z>);
        // The root centers on its own STRIP_W cells, so a strip's X offset is
        // just (half * STRIP_W) cells; Y offset is (row) cells.
        vector target = origin + (<(float)(half * stripW) * cell, (float)gy * cell, 0.0> * rot);
        llSetRegionPos(target);
        llSetRot(rot);
        gDone = TRUE;
        llRegionSay(-77001, "INPLACE|" + (string)gIdx);
        // keep the timer running: it resends INPLACE until we get linked,
        // covering the case where the controller missed our first report
    }

    changed(integer change) {
        if (change & CHANGED_LINK) {
            if (llGetLinkNumber() >= 2) {
                llSetTimerEvent(0.0);
                llRemoveInventory(llGetScriptName());
            }
        }
    }
}
