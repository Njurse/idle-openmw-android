package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.view.Gravity;
import android.widget.LinearLayout;
import android.widget.TextView;

/** The slim readout between the viewport and the orders: three pools, then gold and level. */
final class StatStrip extends LinearLayout {

    private final PoolMeter health;
    private final PoolMeter magicka;
    private final PoolMeter fatigue;
    private final TextView gold;
    private final TextView level;

    StatStrip(Context context) {
        super(context);
        setOrientation(HORIZONTAL);
        setGravity(Gravity.CENTER_VERTICAL);
        setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        setPadding(HudKit.dp(context, 12), HudKit.dp(context, 7), HudKit.dp(context, 12),
                HudKit.dp(context, 7));

        health = pool(context, "Health", Palette.HEALTH);
        magicka = pool(context, "Magicka", Palette.MAGIC);
        fatigue = pool(context, "Fatigue", Palette.FATIGUE);

        LinearLayout purse = new LinearLayout(context);
        purse.setOrientation(VERTICAL);
        purse.setGravity(Gravity.END);
        gold = HudKit.text(context, "--", Palette.GOLD_BRIGHT, 13f, Typeface.BOLD);
        gold.setSingleLine(true);
        level = HudKit.label(context, "level --", Palette.DISABLED);
        // WRAP, not the default MATCH: gold and level must share the same right edge
        purse.addView(gold, HudKit.linear(HudKit.WRAP, HudKit.WRAP, 0f));
        purse.addView(level, HudKit.margins(HudKit.linear(HudKit.WRAP, HudKit.WRAP, 0f), context,
                0, 3, 0, 0));
        addView(purse, HudKit.margins(HudKit.linear(HudKit.WRAP, HudKit.WRAP, 0f),
                context, 2, 0, 0, 0));
    }

    private PoolMeter pool(Context context, String name, int colour) {
        PoolMeter meter = new PoolMeter(context, name, colour);
        addView(meter, HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 0, 0, 12, 0));
        return meter;
    }

    void setPools(float h, float m, float f) {
        health.setFraction(h);
        magicka.setFraction(m);
        fatigue.setFraction(f);
    }

    void setPurse(String goldText, String levelText) {
        gold.setText(goldText);
        level.setText(levelText.toUpperCase());
    }
}
