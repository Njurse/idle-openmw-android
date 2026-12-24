package is.xyz.idle_openmw;

import android.graphics.Path;
import android.graphics.RectF;

/**
 * Line icons for carried things, in the same -1..1 box and engraved style as {@link Glyphs}.
 * {@link Glyphs} falls back to this for ids it does not know, so item glyphs are used the same way:
 * {@code Glyphs.draw(canvas, "item_weapon", cx, cy, radius, stroke)}.
 */
final class ItemGlyphs {

    private ItemGlyphs() {
    }

    /** The glyph id for an item kind, or for a slot when the item is bare. */
    static String forKind(String kind) {
        switch (kind == null ? "" : kind) {
            case "weapon": return "item_weapon";
            case "armor": return "item_armor";
            case "clothing": return "item_clothing";
            case "light": return "item_light";
            default: return "item_misc";
        }
    }

    /** A slot's own glyph: what the paper-doll strip draws, worn or bare. */
    static String forSlot(String slot) {
        switch (slot == null ? "" : slot) {
            case "Helmet": return "item_helmet";
            case "Cuirass":
            case "LeftPauldron":
            case "RightPauldron": return "item_armor";
            case "CarriedRight": return "item_weapon";
            case "CarriedLeft": return "item_shield";
            case "Greaves":
            case "Boots": return "item_boots";
            case "Amulet":
            case "LeftRing":
            case "RightRing": return "item_ring";
            default: return "item_clothing";
        }
    }

    /**
     * A slot name in words. Mirrors SLOT_LABEL in scripts/idle/equipment.lua; the mod sends a label
     * with every item, but a BARE slot has no item to carry one.
     */
    static String label(String slot) {
        switch (slot == null ? "" : slot) {
            case "LeftPauldron": return "L pauldron";
            case "RightPauldron": return "R pauldron";
            case "LeftGauntlet": return "L gauntlet";
            case "RightGauntlet": return "R gauntlet";
            case "LeftRing": return "L ring";
            case "RightRing": return "R ring";
            case "CarriedLeft": return "Left hand";
            case "CarriedRight": return "Right hand";
            default: return slot == null ? "" : slot;
        }
    }

    /** The outline for an id, or null when this class does not draw it. */
    static Path path(String id) {
        Path p = new Path();
        switch (id) {
            case "item_weapon": // sword, point up
                p.moveTo(0f, -0.95f); p.lineTo(0.16f, -0.6f); p.lineTo(0.16f, 0.35f);
                p.lineTo(-0.16f, 0.35f); p.lineTo(-0.16f, -0.6f); p.close();
                p.moveTo(-0.5f, 0.35f); p.lineTo(0.5f, 0.35f);
                p.moveTo(0f, 0.35f); p.lineTo(0f, 0.8f);
                p.addCircle(0f, 0.9f, 0.1f, Path.Direction.CW);
                break;
            case "item_armor": // cuirass
                p.moveTo(-0.45f, -0.85f); p.lineTo(-0.9f, -0.5f); p.lineTo(-0.7f, -0.05f);
                p.lineTo(-0.55f, -0.15f); p.lineTo(-0.55f, 0.85f); p.lineTo(0.55f, 0.85f);
                p.lineTo(0.55f, -0.15f); p.lineTo(0.7f, -0.05f); p.lineTo(0.9f, -0.5f);
                p.lineTo(0.45f, -0.85f); p.quadTo(0f, -0.45f, -0.45f, -0.85f);
                p.moveTo(0f, -0.35f); p.lineTo(0f, 0.85f);
                break;
            case "item_helmet":
                p.moveTo(-0.75f, 0.7f); p.lineTo(-0.75f, -0.1f);
                p.cubicTo(-0.75f, -1.0f, 0.75f, -1.0f, 0.75f, -0.1f);
                p.lineTo(0.75f, 0.7f); p.lineTo(0.3f, 0.7f); p.lineTo(0.3f, 0.1f);
                p.lineTo(-0.3f, 0.1f); p.lineTo(-0.3f, 0.7f); p.close();
                break;
            case "item_shield":
                p.moveTo(-0.75f, -0.8f); p.lineTo(0.75f, -0.8f); p.lineTo(0.75f, 0f);
                p.quadTo(0.75f, 0.6f, 0f, 0.95f); p.quadTo(-0.75f, 0.6f, -0.75f, 0f);
                p.close();
                p.moveTo(0f, -0.8f); p.lineTo(0f, 0.9f);
                break;
            case "item_boots":
                p.moveTo(-0.45f, -0.85f); p.lineTo(0.15f, -0.85f); p.lineTo(0.15f, 0.1f);
                p.lineTo(0.85f, 0.4f); p.lineTo(0.85f, 0.85f); p.lineTo(-0.45f, 0.85f);
                p.close();
                break;
            case "item_ring":
                p.addCircle(0f, 0.25f, 0.6f, Path.Direction.CW);
                p.moveTo(-0.25f, -0.55f); p.lineTo(0f, -0.95f); p.lineTo(0.25f, -0.55f);
                p.close();
                break;
            case "item_clothing": // shirt
                p.moveTo(-0.35f, -0.85f); p.lineTo(-0.95f, -0.45f); p.lineTo(-0.7f, -0.05f);
                p.lineTo(-0.5f, -0.2f); p.lineTo(-0.5f, 0.85f); p.lineTo(0.5f, 0.85f);
                p.lineTo(0.5f, -0.2f); p.lineTo(0.7f, -0.05f); p.lineTo(0.95f, -0.45f);
                p.lineTo(0.35f, -0.85f); p.quadTo(0f, -0.55f, -0.35f, -0.85f);
                break;
            case "item_light": // lantern
                p.addRoundRect(new RectF(-0.45f, -0.45f, 0.45f, 0.75f), 0.2f, 0.2f,
                        Path.Direction.CW);
                p.moveTo(-0.3f, -0.45f); p.quadTo(0f, -1.0f, 0.3f, -0.45f);
                p.moveTo(0f, -0.05f); p.lineTo(0f, 0.45f);
                break;
            case "item_misc": // pouch
                p.moveTo(-0.3f, -0.55f); p.lineTo(0.3f, -0.55f);
                p.moveTo(-0.3f, -0.55f);
                p.cubicTo(-0.95f, 0f, -0.95f, 0.85f, 0f, 0.85f);
                p.cubicTo(0.95f, 0.85f, 0.95f, 0f, 0.3f, -0.55f);
                p.moveTo(-0.4f, -0.85f); p.lineTo(-0.3f, -0.55f);
                p.moveTo(0.4f, -0.85f); p.lineTo(0.3f, -0.55f);
                break;
            default:
                return null;
        }
        return p;
    }
}
