package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.widget.LinearLayout;
import android.widget.TextView;

/** What the character is doing and why: the headline of the orders panel. */
final class IntentCard extends LinearLayout {

    private final TextView goal;
    private final TextView reason;

    IntentCard(Context context) {
        super(context);
        setOrientation(VERTICAL);
        addView(HudKit.label(context, "Doing now", Palette.GOLD));
        goal = HudKit.text(context, "", Palette.PARCHMENT, 19f, Typeface.BOLD);
        addView(goal, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                0, 3, 0, 0));
        reason = HudKit.text(context, "", Palette.TAN, 12f, Typeface.ITALIC);
        reason.setLineSpacing(HudKit.dp(context, 2), 1f);
        addView(reason, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                0, 2, 0, 0));
    }

    void set(String goalText, String reasonText) {
        goal.setText(goalText == null || goalText.isEmpty() ? "Idle" : capitalise(goalText));
        reason.setText(reasonText == null ? "" : reasonText);
    }

    private static String capitalise(String s) {
        return Character.toUpperCase(s.charAt(0)) + s.substring(1);
    }
}
