// -- GoL Tile Positioner ------------------------------------
// Lives inside the "GoL Tile" object in the board's inventory.
// On rez it receives its cell index via start_param, announces
// itself, gets the board config from the controller, teleports to
// its grid slot with llSetRegionPos (no 10m limit, no move loop),
// then self-deletes once it has been linked into the board.
//
// CHANNEL MAP (inlined literals):
//   -77001  assembly: HELLO/INPLACE out, CFG in
// Version: 0.0.10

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
        if (cols <= 0) return;
        integer gx = gIdx % cols;
        integer gy = gIdx / cols;
        vector target = origin + (<(float)gx * cell, (float)gy * cell, 0.0> * rot);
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
