package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * The last few things that happened, newest brightest -- the "check back and see what they did" line
 * of an idle game. Repeats are dropped, so a heartbeat re-sending the same message does not scroll
 * real events away.
 */
final class ActivityTicker extends LinearLayout {

    private static final int LINES = 3;
    private final TextView[] rows = new TextView[LINES];
    private final String[] entries = new String[LINES];
    private final String[] levels = new String[LINES];
    /** The last feed shown, so a heartbeat re-sending the same feed does not redraw it. */
    private String feedKey = "";

    ActivityTicker(Context context) {
        super(context);
        setOrientation(VERTICAL);
        setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        setPadding(HudKit.dp(context, 10), HudKit.dp(context, 6), HudKit.dp(context, 10),
                HudKit.dp(context, 6));
        for (int i = 0; i < LINES; i++) {
            rows[i] = HudKit.text(context, "", Palette.TAN, 11f, Typeface.NORMAL);
            rows[i].setSingleLine(true);
            rows[i].setEllipsize(android.text.TextUtils.TruncateAt.END);
            addView(rows[i], HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                    0, i == 0 ? 0 : 2, 0, 0));
        }
        render();
    }

    /** Newest entry goes on the bottom row. */
    void push(String message) {
        push(message, "info");
    }

    private void push(String message, String level) {
        if (message == null || message.isEmpty() || message.equals(entries[LINES - 1])) {
            return;
        }
        for (int i = 0; i < LINES - 1; i++) {
            entries[i] = entries[i + 1];
            levels[i] = levels[i + 1];
        }
        entries[LINES - 1] = message;
        levels[LINES - 1] = level;
        render();
    }

    /**
     * Show the mod's activity feed (scripts/idle/feed.lua): the newest three entries, each a
     * {message, level}. Unchanged feeds are ignored, so the per-heartbeat call is free.
     */
    void setFeed(java.util.List<String[]> feed) {
        if (feed == null || feed.isEmpty()) {
            return;
        }
        StringBuilder key = new StringBuilder();
        for (String[] e : feed) {
            key.append(e[1]).append('\u0001').append(e[0]).append('\u0002');
        }
        if (key.toString().equals(feedKey)) {
            return;
        }
        feedKey = key.toString();
        int first = Math.max(0, feed.size() - LINES);
        for (int i = 0; i < LINES; i++) {
            entries[i] = null;
            levels[i] = null;
        }
        int row = LINES - (feed.size() - first);
        for (int i = first; i < feed.size(); i++, row++) {
            entries[row] = feed.get(i)[0];
            levels[row] = feed.get(i)[1];
        }
        render();
    }

    /** Warnings and danger keep their colour at every age; everything else fades with age. */
    private static int colourFor(String level, boolean newest, int row) {
        if ("bad".equals(level)) {
            return newest ? Palette.HEALTH : Palette.withAlpha(Palette.HEALTH, 170);
        }
        if ("warn".equals(level)) {
            return newest ? Palette.AMBER : Palette.withAlpha(Palette.AMBER, 170);
        }
        return newest ? Palette.PARCHMENT : Palette.withAlpha(Palette.TAN, row == 0 ? 90 : 150);
    }

    private void render() {
        for (int i = 0; i < LINES; i++) {
            boolean newest = i == LINES - 1;
            String e = entries[i];
            // Only lines that exist take space (no empty gap above the first), but the newest row
            // is always there, so the well never collapses below one line.
            boolean show = e != null || newest;
            rows[i].setVisibility(show ? VISIBLE : GONE);
            rows[i].setText(e == null ? "Nothing yet. Give an order." : "\u25C6  " + e);
            rows[i].setTextColor(colourFor(levels[i], newest, i));
        }
    }
}
