package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.TextView;

/**
 * The game window: SDL's surface (or a stand-in card), gilt frame, a place banner along the bottom
 * and a small mode chip in the corner. Overlays are quiet on purpose -- the world is the star.
 */
final class ViewportFrame extends FrameLayout {

    private final FrameLayout slot;
    private final TextView placeholder;
    private final TextView banner;
    private final TextView chip;

    ViewportFrame(Context context) {
        super(context);
        int edge = HudKit.dp(context, 4);
        setBackgroundDrawable(new Ornament.Frame(context, Ornament.PLATE));
        setPadding(edge, edge, edge, edge);

        slot = new FrameLayout(context);
        slot.setBackgroundColor(Palette.EBONY_DEEP);
        addView(slot, new LayoutParams(HudKit.MATCH, HudKit.MATCH));

        placeholder = HudKit.text(context, "Game view", Palette.DISABLED, 12f, Typeface.BOLD);
        placeholder.setGravity(Gravity.CENTER);
        addView(placeholder, new LayoutParams(HudKit.MATCH, HudKit.MATCH));

        banner = HudKit.text(context, "", Palette.PARCHMENT, 12f, Typeface.ITALIC);
        banner.setBackgroundColor(Palette.withAlpha(Palette.EBONY_DEEP, 190));
        banner.setPadding(HudKit.dp(context, 12), HudKit.dp(context, 6), HudKit.dp(context, 12),
                HudKit.dp(context, 6));
        banner.setSingleLine(true);
        banner.setVisibility(View.GONE);
        addView(banner, new LayoutParams(HudKit.MATCH, HudKit.WRAP, Gravity.BOTTOM));

        chip = HudKit.text(context, "", Palette.GOLD_BRIGHT, 10f, Typeface.BOLD);
        chip.setLetterSpacing(0.14f);
        chip.setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        chip.setPadding(HudKit.dp(context, 9), HudKit.dp(context, 4), HudKit.dp(context, 9),
                HudKit.dp(context, 4));
        LayoutParams chipParams = new LayoutParams(HudKit.WRAP, HudKit.WRAP,
                Gravity.TOP | Gravity.END);
        int gap = HudKit.dp(context, 8);
        chipParams.setMargins(gap, gap, gap, gap);
        addView(chip, chipParams);
    }

    void setGameView(View game) {
        placeholder.setVisibility(View.GONE);
        slot.removeAllViews();
        slot.addView(game, new LayoutParams(HudKit.MATCH, HudKit.MATCH));
    }

    void setPlaceholder(String message) {
        placeholder.setText(message);
        placeholder.setVisibility(View.VISIBLE);
    }

    void setCaption(String text) {
        boolean has = text != null && !text.isEmpty();
        banner.setText(has ? text : "");
        banner.setVisibility(has ? View.VISIBLE : View.GONE);
    }

    /** The control mode, drawn as a corner chip ("AUTO", "MANUAL"). Empty hides it. */
    void setMode(String mode) {
        boolean has = mode != null && !mode.isEmpty();
        chip.setText(has ? mode.toUpperCase() : "");
        chip.setVisibility(has ? View.VISIBLE : View.GONE);
    }
}
