package is.xyz.idle_openmw;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * What the engine says the character carries and wears: the model behind the inventory screen.
 *
 * Parsed from the `inventory` object scripts/idle/appInventory.lua builds. The mod decides the order
 * (worn first, then wearable, then the rest) and the cap, so this class only reads; it never sorts.
 * A missing or damaged object gives {@link #EMPTY} rather than an exception, like the rest of
 * {@link Bridge}: the screen is the only thing the player can see.
 */
final class InventoryModel {

    /** One carried stack. Numbers the engine did not give are -1 (or 0 for a count). */
    static final class Item {
        final String id;
        final String name;
        final String kind;
        final String slot;
        final String slotLabel;
        final String statLabel;
        final int count;
        final int stat;
        final int value;
        final float weight;
        final boolean worn;
        final boolean pinned;
        final boolean canWear;

        Item(JSONObject o) {
            id = o.optString("id", "");
            name = o.optString("name", id);
            kind = o.optString("kind", "other");
            slot = o.optString("slot", "");
            slotLabel = o.optString("slotLabel", slot);
            statLabel = o.optString("statLabel", "");
            count = o.optInt("count", 1);
            stat = o.optInt("stat", -1);
            value = o.optInt("value", -1);
            weight = (float) o.optDouble("weight", -1);
            worn = o.optBoolean("worn", false);
            pinned = o.optBoolean("pinned", false);
            canWear = o.optBoolean("canWear", false);
        }

        /** "damage 8" / "armor 18", or "" when the record gave no figure. */
        String statText() {
            return stat >= 0 && !statLabel.isEmpty() ? statLabel + " " + stat : "";
        }
    }

    static final InventoryModel EMPTY = new InventoryModel(null);

    final List<Item> items;
    /** Slots the player dressed by hand, which the automatic picker leaves alone. */
    final List<String> pinned;
    /** How many things are carried, before the mod's cap on the list. */
    final int total;

    InventoryModel(JSONObject o) {
        List<Item> list = new ArrayList<>();
        List<String> slots = new ArrayList<>();
        int count = 0;
        if (o != null) {
            JSONArray rows = o.optJSONArray("items");
            for (int i = 0; rows != null && i < rows.length(); i++) {
                JSONObject row = rows.optJSONObject(i);
                if (row != null && !row.optString("id", "").isEmpty()) {
                    list.add(new Item(row));
                }
            }
            JSONArray pins = o.optJSONArray("pinned");
            for (int i = 0; pins != null && i < pins.length(); i++) {
                slots.add(pins.optString(i));
            }
            count = o.optInt("total", list.size());
        }
        items = Collections.unmodifiableList(list);
        pinned = Collections.unmodifiableList(slots);
        total = count;
    }

    Item find(String id) {
        for (Item item : items) {
            if (item.id.equals(id)) {
                return item;
            }
        }
        return null;
    }

    /** The worn item in a slot, or null when the slot is bare. */
    Item wornIn(String slot) {
        for (Item item : items) {
            if (item.worn && item.slot.equals(slot)) {
                return item;
            }
        }
        return null;
    }

    boolean isPinned(String slot) {
        return pinned.contains(slot);
    }
}
