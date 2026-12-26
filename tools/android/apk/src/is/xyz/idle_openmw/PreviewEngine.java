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

    // --- a canned conversation, so the TALK view can be used and photographed without an engine ---
    private static final String[][] LINES = {
        { "background", "I am Arrille. I keep this tradehouse, and I hear everything that passes through Seyda Neen. Mind the mudcrabs on the road." },
        { "latest rumors", "They say the Census and Excise men are asking after a prisoner who was let out of the Imperial ship. A man could do worse than keep his head down." },
        { "Seyda Neen", "A poor little port, but the guard keeps it quiet. Fargoth the Bosmer drinks too much, and Hrisskar will tell you she is the best fighter here." },
        { "Fargoth", "Sneaky little Bosmer. He has a ring he is proud of. I would not trust him with my coin purse." },
        { "my trade", "Mostly I sell rope, lanterns and cheap spirits. I will also buy your spare blades, if they are not too notched." },
    };
    /** Below 0 keeps the fixture's own health; set by an adb extra to photograph the low states. */
    float health = -1f;
    private boolean talking;
    private boolean wired;
    private String said = "Welcome, outlander. Looking for rooms? Or just warming your hands?";
    private String pending = "";
    private final List<String> heard = new ArrayList<>();

    /** Open the canned conversation (the `talk` order, or an adb extra); `wired` mimics patch 0007. */
    void startTalk(boolean wiredTopics) {
        talking = true;
        wired = wiredTopics;
        pending = "";
        heard.clear();
        said = "Welcome, outlander. Looking for rooms? Or just warming your hands?";
    }

    private JSONObject conversation() throws JSONException {
        JSONObject c = new JSONObject();
        if (!talking) {
            return c.put("active", false);
        }
        JSONArray topics = new JSONArray();
        for (String name : heard) {
            topics.put(new JSONObject().put("name", name).put("seen", true));
        }
        for (String[] line : LINES) {
            if (!heard.contains(line[0])) {
                topics.put(new JSONObject().put("name", line[0]).put("seen", false));
            }
        }
        JSONArray services = new JSONArray().put("Barter").put("Repair").put("Travel");
        return c.put("active", true).put("npc", "Arrille").put("text", said)
                .put("pending", wired ? "" : pending).put("wired", wired).put("topics", topics)
                .put("services", services).put("holding", true);
    }

    private boolean handleTalk(String verb, JSONObject command) {
        if ("talk".equals(verb)) {
            startTalk(wired);
            return true;
        }
        if (!talking) {
            return false;
        }
        if ("goodbye".equals(verb)) {
            talking = false;
            return true;
        }
        if ("topic".equals(verb)) {
            String topic = command.optString("topic", "");
            pending = topic;
            for (String[] line : LINES) {
                if (line[0].equals(topic) && wired) {
                    said = line[1];
                    if (!heard.contains(topic)) {
                        heard.add(topic);
                    }
                }
            }
            return true;
        }
        return false;
    }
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
            if (handleTalk(verb, command)) {
                return report();
            }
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
            root.put("conversation", conversation());
            if (health >= 0f) {
                root.getJSONObject("status").put("healthFraction", health);
            }
            return root.toString();
        } catch (JSONException e) {
            return Bridge.FIXTURE;
        }
    }
}
