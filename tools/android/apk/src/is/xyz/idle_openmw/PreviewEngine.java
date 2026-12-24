package is.xyz.idle_openmw;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/**
 * A stand-in for the mod's outfit rules, for the UI-only build (AppActivity), where no engine runs.
 *
 * WHY THIS EXISTS
 * The emulator can never load the arm64 engine (docs/android.md), so without this the inventory
 * screen could be drawn but never USED on this machine: a tap would log a command and nothing
 * would change. This class answers `equip`, `unequip` and `unpin` the way the mod does -- an equip
 * or unequip by hand pins the slot, `unpin` hands it back, and an item displaces whatever was in
 * its slot -- and pushes a fresh report through the SAME Bridge path the engine uses. What a
 * screenshot then shows is the real screen reacting to real commands.
 *
 * It is NOT the rules: scripts/idle/appInventory.lua and the director own those, with specs. If the
 * two disagree, the mod is right; this only has to be good enough to exercise the screen.
 */
final class PreviewEngine {

    private static final class Piece {
        final String id;
        final String name;
        final String kind;
        final String slot;
        final String slotLabel;
        final int stat;
        final float weight;
        final int value;
        final int count;
        boolean worn;

        Piece(String id, String name, String kind, String slot, int stat, float weight, int value,
                int count, boolean worn) {
            this.id = id;
            this.name = name;
            this.kind = kind;
            this.slot = slot;
            this.slotLabel = ItemGlyphs.label(slot);
            this.stat = stat;
            this.weight = weight;
            this.value = value;
            this.count = count;
            this.worn = worn;
        }
    }

    private final List<Piece> pieces = new ArrayList<>();
    private final List<String> pinned = new ArrayList<>();

    PreviewEngine() {
        pieces.add(new Piece("chitin_cuirass", "Chitin Cuirass", "armor", "Cuirass", 18, 12f, 120, 1, true));
        pieces.add(new Piece("iron_dagger", "Iron Dagger", "weapon", "CarriedRight", 8, 4f, 20, 1, true));
        pieces.add(new Piece("steel_longsword", "Steel Longsword", "weapon", "CarriedRight", 14, 12f, 150, 1, false));
        pieces.add(new Piece("netch_helm", "Netch Leather Helm", "armor", "Helmet", 9, 3f, 60, 1, false));
        pieces.add(new Piece("iron_boots", "Iron Boots", "armor", "Boots", 12, 15f, 40, 1, false));
        pieces.add(new Piece("steel_shield", "Steel Shield", "armor", "CarriedLeft", 16, 14f, 90, 1, false));
        pieces.add(new Piece("ring_of_luck", "Ring of Luck", "clothing", "LeftRing", -1, 0.1f, 400, 1, false));
        pieces.add(new Piece("common_shirt", "Common Shirt", "clothing", "Shirt", -1, 1f, 5, 1, false));
        pieces.add(new Piece("lantern", "Lantern", "light", "CarriedLeft", -1, 4f, 25, 1, false));
        pieces.add(new Piece("lockpick", "Lockpick", "lockpick", "", -1, 0.2f, 15, 7, false));
        pieces.add(new Piece("potion_cure", "Cure Common Disease", "potion", "", -1, 0.5f, 30, 3, false));
        pieces.add(new Piece("ash_yam", "Ash Yam", "ingredient", "", -1, 0.5f, 3, 6, false));
    }

    /** Apply one command line the app sent. Returns the report to show next, or null for no change. */
    String handle(String commandJson) {
        try {
            JSONObject command = new JSONObject(commandJson);
            JSONObject payload = command.optJSONObject("payload");
            String verb = command.optString("command", "");
            if (payload == null) {
                return null;
            }
            if ("equip".equals(verb)) {
                Piece piece = find(payload.optString("id", ""));
                if (piece == null || piece.slot.isEmpty()) {
                    return null;
                }
                for (Piece other : pieces) {
                    if (other.worn && other.slot.equals(piece.slot)) {
                        other.worn = false;
                    }
                }
                piece.worn = true;
                pin(piece.slot);
            } else if ("unequip".equals(verb)) {
                String slot = payload.optString("slot", "");
                for (Piece other : pieces) {
                    if (other.worn && other.slot.equals(slot)) {
                        other.worn = false;
                    }
                }
                pin(slot);
            } else if ("unpin".equals(verb)) {
                pinned.remove(payload.optString("slot", ""));
            } else {
                return null;
            }
            return report();
        } catch (JSONException e) {
            return null;
        }
    }

    private void pin(String slot) {
        if (!pinned.contains(slot)) {
            pinned.add(slot);
        }
    }

    private Piece find(String id) {
        for (Piece piece : pieces) {
            if (piece.id.equals(id)) {
                return piece;
            }
        }
        return null;
    }

    /** The Bridge fixture with this engine's inventory in it, in the mod's own wire shape. */
    String report() {
        try {
            JSONObject root = new JSONObject(Bridge.FIXTURE);
            JSONObject inventory = new JSONObject();
            JSONArray items = new JSONArray();
            // The mod's order: worn first, then wearable, then the rest. The list is already so.
            List<Piece> ordered = new ArrayList<>();
            for (Piece piece : pieces) {
                if (piece.worn) {
                    ordered.add(piece);
                }
            }
            for (Piece piece : pieces) {
                if (!piece.worn && !piece.slot.isEmpty()) {
                    ordered.add(piece);
                }
            }
            for (Piece piece : pieces) {
                if (!piece.worn && piece.slot.isEmpty()) {
                    ordered.add(piece);
                }
            }
            for (Piece piece : ordered) {
                JSONObject row = new JSONObject();
                row.put("id", piece.id).put("name", piece.name).put("kind", piece.kind)
                        .put("count", piece.count).put("worn", piece.worn)
                        .put("weight", piece.weight).put("value", piece.value);
                if (!piece.slot.isEmpty()) {
                    row.put("slot", piece.slot).put("slotLabel", piece.slotLabel).put("canWear", true);
                    if (pinned.contains(piece.slot)) {
                        row.put("pinned", true);
                    }
                }
                if (piece.stat >= 0) {
                    row.put("stat", piece.stat).put("statLabel", "armor".equals(piece.kind) ? "armor" : "damage");
                }
                items.put(row);
            }
            inventory.put("items", items).put("total", items.length());
            JSONArray pins = new JSONArray();
            for (String slot : pinned) {
                pins.put(slot);
            }
            inventory.put("pinned", pins);
            root.put("inventory", inventory);
            return root.toString();
        } catch (JSONException e) {
            return Bridge.FIXTURE;
        }
    }
}
