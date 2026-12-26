package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.view.Gravity;
import android.widget.LinearLayout;
import android.widget.TextView;

/** What the character is doing and why: the headline of the orders panel. */
final class IntentCard extends LinearLayout {

    private final TextView goal;
    private final TextView reason;

    IntentCard(Context context) {
        super(context);
        setOrientation(VERTICAL);
        addView(new TitleBar(context, "Doing now", 13f), HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
        goal = HudKit.text(context, "", Palette.GOLD_BRIGHT, 21f, Typeface.BOLD);
        goal.setGravity(Gravity.CENTER_HORIZONTAL);
        addView(goal, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                0, 3, 0, 0));
        reason = HudKit.text(context, "", Palette.TAN, 13f, Typeface.ITALIC);
        reason.setGravity(Gravity.CENTER_HORIZONTAL);
        reason.setLineSpacing(HudKit.dp(context, 2), 1f);
        addView(reason, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                0, 2, 0, 0));
    }

    void set(String goalText, String reasonText) {
        String next = goalText == null || goalText.isEmpty() ? "Idle"
                : capitalise(goalText.replace('_', ' '));
        if (!next.contentEquals(goal.getText())) {
            // a change of mind is an event: let it arrive rather than swap
            goal.setText(next);
            goal.setAlpha(0f);
            goal.animate().alpha(1f).setDuration(320).start();
        }
        reason.setText(reasonText == null ? "" : reasonText);
    }

    private static String capitalise(String s) {
        return Character.toUpperCase(s.charAt(0)) + s.substring(1);
    }
}
