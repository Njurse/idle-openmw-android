package is.xyz.idle_openmw;

import org.json.JSONException;
import org.json.JSONObject;

/**
 * The three outfit orders the inventory screen can give, as the JSON the mod's
 * appPayload.command() reads. The verbs and payload keys are the contract
 * (scripts/idle/appInventory.lua checkPayload); the mod refuses anything else with a reason.
 */
final class OutfitCommands {

    private OutfitCommands() {
    }

    /** Put a carried item on; the mod works out the slot from the item. */
    static String equip(String itemId) {
        return build("equip", "id", itemId);
    }

    /** Take whatever is in a slot off. */
    static String unequip(String slot) {
        return build("unequip", "slot", slot);
    }

    /** Hand a slot the player dressed by hand back to the automatic picker. */
    static String unpin(String slot) {
        return build("unpin", "slot", slot);
    }

    private static String build(String command, String key, String value) {
        try {
            JSONObject payload = new JSONObject().put(key, value);
            return new JSONObject().put("command", command).put("payload", payload).toString();
        } catch (JSONException e) {
            // put() only throws for a non-finite number; a string cannot. Still: never throw here.
            return "{\"command\":\"" + command + "\"}";
        }
    }
}
