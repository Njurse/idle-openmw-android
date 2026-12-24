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
        if (message == null || message.isEmpty() || message.equals(entries[LINES - 1])) {
            return;
        }
        for (int i = 0; i < LINES - 1; i++) {
            entries[i] = entries[i + 1];
        }
        entries[LINES - 1] = message;
        render();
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
            rows[i].setTextColor(newest ? Palette.PARCHMENT
                    : Palette.withAlpha(Palette.TAN, i == 0 ? 90 : 150));
        }
    }
}
