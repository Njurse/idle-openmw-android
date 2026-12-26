package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.View;
import android.widget.GridLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * The inventory screen: what the character wears, what they carry, and what the player would have
 * them put on. A PLATE panel that takes the place of the order panel (see docs/hud-design.md), over
 * a dimmed viewport.
 *
 *   ====<> PACK 14 things <>====              [ Close ]
 *   [helm][cuirass][R hand][L hand][greaves][boots]...   worn-slot strip (scrolls sideways)
 *   [ item ][ item ][ item ][ item ]                      the pack, worn first
 *   [ item ][ item ] ...
 *   DETAIL  name / slot / damage / weight          [ Put on ] [ Let them choose ]
 *   WEIGHT 35 / 90                                       1,240 gold
 *
 * THE PLAYER DIRECTS, THE CHARACTER WEARS. Tapping an item selects it; "Put on" sends an `equip`
 * order, and the character keeps it on: a slot dressed by hand is PINNED in the mod, so the
 * automatic gear picker will not swap it back. "Let them choose" sends `unpin`. This class draws and
 * reports taps; it never decides what is better gear (that is scripts/idle/gear.lua).
 */
final class InventoryPanel extends LinearLayout {

    /** Where orders and one-line messages go. Implemented by AppUi.Shell. */
    interface Host {
        void send(String json);

        void say(String line);

        void close();
    }

    /** The slots the strip always shows; any other slot appears only while worn or pinned. */
    private static final String[] CORE_SLOTS = {
            "Helmet", "Cuirass", "CarriedRight", "CarriedLeft",
            "Greaves", "Boots", "Amulet", "LeftRing" };

    private static final int COLUMNS = 4;

    private final Host host;
    private final TitleBar count;
    private final LinearLayout strip;
    private final GridLayout grid;
    private final TextView detailTitle;
    private final TextView detailMeta;
    private final TextView primary;
    private final TextView secondary;
    private final TextView weight;
    private final TextView gold;

    private final List<GearTile> gridTiles = new ArrayList<>();
    private final List<String> gridIds = new ArrayList<>();
    private final List<GearTile> stripTiles = new ArrayList<>();
    private final List<String> stripSlots = new ArrayList<>();

    private InventoryModel model = InventoryModel.EMPTY;
    private String selectedItem = "";
    private String selectedSlot = "";
    private String shownKey = "";
    private Runnable primaryAction;
    private Runnable secondaryAction;

    InventoryPanel(Context context, Host host) {
        super(context);
        this.host = host;
        setOrientation(VERTICAL);
        setBackgroundDrawable(new Ornament.Frame(context, Ornament.PLATE));
        setPadding(HudKit.dp(context, 14), HudKit.dp(context, 12), HudKit.dp(context, 14),
                HudKit.dp(context, 10));

        // --- header ---
        LinearLayout header = new LinearLayout(context);
        header.setGravity(Gravity.CENTER_VERTICAL);
        count = new TitleBar(context, "Pack", 15f);
        header.addView(count, HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 0, 0, 8, 0));
        TextView close = HudKit.plate(context, "Close", new Runnable() {
            @Override
            public void run() {
                InventoryPanel.this.host.close();
            }
        });
        close.setPadding(HudKit.dp(context, 18), 0, HudKit.dp(context, 18), 0);
        close.setTextSize(13f);
        header.addView(close, HudKit.linear(HudKit.WRAP, HudKit.dp(context, 40), 0f));
        addView(header, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));

        // --- worn strip ---
        HorizontalScrollView stripScroll = new HorizontalScrollView(context);
        stripScroll.setHorizontalScrollBarEnabled(false);
        strip = new LinearLayout(context);
        strip.setOrientation(HORIZONTAL);
        stripScroll.addView(strip, new HorizontalScrollView.LayoutParams(HudKit.WRAP, HudKit.MATCH));
        addView(stripScroll, HudKit.margins(
                HudKit.linear(HudKit.MATCH, HudKit.dp(context, 70), 0f), context, -2, 6, -2, 0));

        // --- the pack ---
        ScrollView scroll = new ScrollView(context);
        scroll.setVerticalScrollBarEnabled(false);
        scroll.setVerticalFadingEdgeEnabled(true);
        scroll.setFadingEdgeLength(HudKit.dp(context, 26));
        grid = new GridLayout(context);
        grid.setColumnCount(COLUMNS);
        scroll.addView(grid, new ScrollView.LayoutParams(HudKit.MATCH, HudKit.WRAP));
        addView(scroll, HudKit.margins(HudKit.linear(HudKit.MATCH, 0, 1f), context, -2, 6, -2, 0));

        // --- detail ---
        LinearLayout detail = new LinearLayout(context);
        detail.setOrientation(VERTICAL);
        detail.setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        detail.setPadding(HudKit.dp(context, 12), HudKit.dp(context, 8), HudKit.dp(context, 12),
                HudKit.dp(context, 8));
        detailTitle = HudKit.text(context, "", Palette.PARCHMENT, 14f, Typeface.BOLD);
        detailTitle.setSingleLine(true);
        detail.addView(detailTitle, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
        detailMeta = HudKit.text(context, "", Palette.DISABLED, 11f, Typeface.ITALIC);
        detailMeta.setLines(2);
        detail.addView(detailMeta, HudKit.margins(
                HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 0, 3, 0, 0));
        LinearLayout buttons = new LinearLayout(context);
        primary = HudKit.plate(context, "", new Runnable() {
            @Override
            public void run() {
                if (primaryAction != null) {
                    primaryAction.run();
                }
            }
        });
        secondary = HudKit.plate(context, "", new Runnable() {
            @Override
            public void run() {
                if (secondaryAction != null) {
                    secondaryAction.run();
                }
            }
        });
        int padX = HudKit.dp(context, 10);
        int padY = HudKit.dp(context, 11);
        primary.setPadding(padX, padY, padX, padY);
        secondary.setPadding(padX, padY, padX, padY);
        buttons.addView(primary, HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 0, 0, 3, 0));
        buttons.addView(secondary, HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 3, 0, 0, 0));
        detail.addView(buttons, HudKit.margins(
                HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 0, 8, 0, 0));
        addView(detail, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 0, 8, 0, 0));

        // --- footer ---
        LinearLayout footer = new LinearLayout(context);
        footer.setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        footer.setGravity(Gravity.CENTER_VERTICAL);
        footer.setPadding(HudKit.dp(context, 12), HudKit.dp(context, 6), HudKit.dp(context, 12),
                HudKit.dp(context, 6));
        weight = HudKit.text(context, "", Palette.PARCHMENT, 12f, Typeface.NORMAL);
        footer.addView(weight, HudKit.linear(0, HudKit.WRAP, 1f));
        gold = HudKit.text(context, "", Palette.GOLD_BRIGHT, 12f, Typeface.NORMAL);
        footer.addView(gold, HudKit.linear(HudKit.WRAP, HudKit.WRAP, 0f));
        addView(footer, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 0, 6, 0, 0));

        bindDetail();
    }

    /** Draw an engine report. Cheap to call on every push: the grid is rebuilt only when it changed. */
    void setModel(InventoryModel next, float carried, float capacity, int goldAmount) {
        model = next == null ? InventoryModel.EMPTY : next;
        count.setNote(model.total == 0 ? "nothing carried"
                : model.total + (model.total == 1 ? " thing" : " things"));
        weight.setText(capacity > 0
                ? "WEIGHT  " + Math.round(carried) + " / " + Math.round(capacity)
                : "WEIGHT  --");
        gold.setText(goldAmount >= 0
                ? NumberFormat.getIntegerInstance(Locale.US).format(goldAmount) + " gold" : "-- gold");

        String key = keyOf(model);
        if (!key.equals(shownKey)) {
            shownKey = key;
            rebuild();
        }
        if (selectedItem.isEmpty() && selectedSlot.isEmpty() && !model.items.isEmpty()) {
            // Never open on an empty detail box: start with the first (worn) thing picked.
            selectedItem = model.items.get(0).id;
        }
        refreshSelection();
        bindDetail();
    }

    /** Everything that changes how the lists look, as one string. */
    private static String keyOf(InventoryModel m) {
        StringBuilder key = new StringBuilder();
        for (InventoryModel.Item item : m.items) {
            key.append(item.id).append(':').append(item.count).append(item.worn ? 'w' : '-')
                    .append(item.pinned ? 'p' : '-').append('|');
        }
        for (String slot : m.pinned) {
            key.append('#').append(slot);
        }
        return key.toString();
    }

    private void rebuild() {
        Context context = getContext();

        // The strip: the core slots, then any other worn or pinned slot.
        strip.removeAllViews();
        stripTiles.clear();
        stripSlots.clear();
        List<String> slots = new ArrayList<>();
        for (String slot : CORE_SLOTS) {
            slots.add(slot);
        }
        for (InventoryModel.Item item : model.items) {
            if (item.worn && !item.slot.isEmpty() && !slots.contains(item.slot)) {
                slots.add(item.slot);
            }
        }
        for (String slot : model.pinned) {
            if (!slots.contains(slot)) {
                slots.add(slot);
            }
        }
        for (final String slot : slots) {
            InventoryModel.Item worn = model.wornIn(slot);
            GearTile tile = new GearTile(context);
            tile.set(ItemGlyphs.forSlot(slot), ItemGlyphs.label(slot),
                    worn == null ? "bare" : worn.name, worn != null, model.isPinned(slot),
                    worn == null);
            tile.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View view) {
                    selectedSlot = slot;
                    selectedItem = "";
                    refreshSelection();
                    bindDetail();
                }
            });
            LayoutParams params = HudKit.margins(
                    HudKit.linear(HudKit.dp(context, 88), HudKit.MATCH, 0f), context, 2, 0, 2, 0);
            strip.addView(tile, params);
            stripTiles.add(tile);
            stripSlots.add(slot);
        }

        // The pack.
        grid.removeAllViews();
        gridTiles.clear();
        gridIds.clear();
        if (model.items.isEmpty()) {
            TextView empty = HudKit.text(context,
                    "Nothing to show yet.\nWhat the character carries appears here.",
                    Palette.DISABLED, 12f, Typeface.ITALIC);
            empty.setGravity(Gravity.CENTER);
            GridLayout.LayoutParams params = new GridLayout.LayoutParams(
                    GridLayout.spec(0), GridLayout.spec(0, COLUMNS, 1f));
            params.width = HudKit.MATCH;
            params.setMargins(0, HudKit.dp(context, 28), 0, 0);
            grid.addView(empty, params);
            return;
        }
        for (final InventoryModel.Item item : model.items) {
            GearTile tile = new GearTile(context);
            tile.set((item.slot.isEmpty() ? ItemGlyphs.forKind(item.kind) : ItemGlyphs.forSlot(item.slot)), item.name,
                    item.count > 1 ? "x" + item.count : item.statText(),
                    item.worn, item.pinned, !item.canWear && !item.worn);
            tile.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View view) {
                    selectedItem = item.id;
                    selectedSlot = "";
                    refreshSelection();
                    bindDetail();
                }
            });
            GridLayout.LayoutParams params = new GridLayout.LayoutParams(
                    GridLayout.spec(GridLayout.UNDEFINED, 1f),
                    GridLayout.spec(GridLayout.UNDEFINED, 1f));
            params.width = 0;
            params.height = HudKit.dp(context, 78);
            int gap = HudKit.dp(context, 2.5f);
            params.setMargins(gap, gap, gap, gap);
            grid.addView(tile, params);
            gridTiles.add(tile);
            gridIds.add(item.id);
        }
    }

    private void refreshSelection() {
        for (int i = 0; i < gridTiles.size(); i++) {
            gridTiles.get(i).setPicked(gridIds.get(i).equals(selectedItem));
        }
        for (int i = 0; i < stripTiles.size(); i++) {
            stripTiles.get(i).setPicked(stripSlots.get(i).equals(selectedSlot));
        }
    }

    // --- the detail bar and its orders ---

    private void showButton(TextView button, String label) {
        button.setText(label);
        button.setVisibility(label.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void bindDetail() {
        primaryAction = null;
        secondaryAction = null;
        final InventoryModel.Item item = selectedItem.isEmpty() ? null : model.find(selectedItem);
        if (item != null) {
            bindItem(item);
        } else if (!selectedSlot.isEmpty()) {
            bindSlot(selectedSlot);
        } else {
            detailTitle.setText("Dress your character");
            detailMeta.setText("Tap something, then put it on. They will keep it on.");
            showButton(primary, "");
            showButton(secondary, "");
        }
    }

    private void bindItem(final InventoryModel.Item item) {
        detailTitle.setText(item.name);
        StringBuilder meta = new StringBuilder();
        meta.append(item.slot.isEmpty() ? item.kind : item.slotLabel);
        if (!item.statText().isEmpty()) {
            meta.append("  \u00B7  ").append(item.statText());
        }
        if (item.weight >= 0) {
            meta.append("  \u00B7  ").append(String.format(Locale.US, "%.1f", item.weight)).append(" wt");
        }
        if (item.value >= 0) {
            meta.append("  \u00B7  ").append(item.value).append(" g");
        }
        if (item.count > 1) {
            meta.append("  \u00B7  x").append(item.count);
        }
        if (item.pinned) {
            meta.append("\nYour choice: the character will not swap this slot by themselves.");
        } else if (item.worn) {
            meta.append("\nWorn. The character may still swap it for something better.");
        }
        detailMeta.setText(meta);

        if (item.worn) {
            showButton(primary, "Take off");
            primaryAction = new Runnable() {
                @Override
                public void run() {
                    host.send(OutfitCommands.unequip(item.slot));
                    host.say("Taking off " + item.name);
                }
            };
        } else if (item.canWear) {
            showButton(primary, "Put on");
            primaryAction = new Runnable() {
                @Override
                public void run() {
                    host.send(OutfitCommands.equip(item.id));
                    host.say("Putting on " + item.name);
                }
            };
        } else {
            showButton(primary, "");
        }
        bindUnpin(item.slot);
    }

    private void bindSlot(final String slot) {
        final InventoryModel.Item worn = model.wornIn(slot);
        detailTitle.setText(ItemGlyphs.label(slot));
        detailMeta.setText((worn == null ? "Bare." : "Wearing " + worn.name + ".")
                + (model.isPinned(slot) ? "\nYour choice: the character will not dress this by themselves."
                        : ""));
        if (worn != null) {
            showButton(primary, "Take off");
            primaryAction = new Runnable() {
                @Override
                public void run() {
                    host.send(OutfitCommands.unequip(slot));
                    host.say("Taking off " + worn.name);
                }
            };
        } else {
            showButton(primary, "");
        }
        bindUnpin(slot);
    }

    /** The second button: give a hand-dressed slot back to the automatic picker. */
    private void bindUnpin(final String slot) {
        if (!slot.isEmpty() && model.isPinned(slot)) {
            showButton(secondary, "Let them choose");
            secondaryAction = new Runnable() {
                @Override
                public void run() {
                    host.send(OutfitCommands.unpin(slot));
                    host.say(ItemGlyphs.label(slot) + ": back to the character's choice");
                }
            };
        } else {
            showButton(secondary, "");
        }
    }
}
