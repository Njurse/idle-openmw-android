package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.animation.OvershootInterpolator;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Small shared helpers for the HUD views: density, text and plate buttons.
 *
 * Kept apart from AppUi so each HUD piece (StatStrip, OrderDock, PortraitCard, ...) can stay a small
 * file of its own without copying the same three helpers.
 */
final class HudKit {

    private HudKit() {
    }

    static int dp(Context context, float value) {
        return Math.round(context.getResources().getDisplayMetrics().density * value);
    }

    static float density(Context context) {
        return context.getResources().getDisplayMetrics().density;
    }

    /**
     * A serif text view. Morrowind's own face is not shippable here (the app carries no resources),
     * so the platform serif stands in for it.
     */
    static TextView text(Context context, CharSequence value, int colour, float sizeSp, int style) {
        TextView view = new TextView(context);
        view.setText(value);
        view.setTextColor(colour);
        view.setTextSize(TypedValue.COMPLEX_UNIT_SP, sizeSp);
        view.setTypeface(Typeface.SERIF, style);
        view.setIncludeFontPadding(false);
        return view;
    }

    /** Small spaced capitals, the HUD's label voice ("CURRENT ORDER", "HEALTH"). */
    static TextView label(Context context, String value, int colour) {
        TextView view = text(context, value.toUpperCase(), colour, 9f, Typeface.BOLD);
        view.setLetterSpacing(0.14f);
        return view;
    }

    /**
     * The press every control shares: it sinks under the finger and springs back. View properties
     * only, so nothing is redrawn while it runs.
     */
    static void sink(View view, MotionEvent event) {
        int action = event.getActionMasked();
        if (action == MotionEvent.ACTION_DOWN) {
            view.animate().scaleX(0.95f).scaleY(0.95f).translationY(density(view.getContext()) * 1.5f)
                    .setDuration(60).setInterpolator(null).start();
        } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
            view.animate().scaleX(1f).scaleY(1f).translationY(0f).setDuration(190)
                    .setInterpolator(new OvershootInterpolator(2.2f)).start();
        }
    }

    static LinearLayout.LayoutParams linear(int width, int height, float weight) {
        return new LinearLayout.LayoutParams(width, height, weight);
    }

    static LinearLayout.LayoutParams margins(LinearLayout.LayoutParams params, Context context,
            float left, float top, float right, float bottom) {
        params.setMargins(dp(context, left), dp(context, top), dp(context, right),
                dp(context, bottom));
        return params;
    }

    /** A framed tap target made of a TextView: no platform Button chrome on this screen. */
    static TextView plate(Context context, String label, final Runnable action) {
        TextView button = text(context, label, Palette.TAN, 12f, Typeface.BOLD);
        button.setGravity(Gravity.CENTER);
        button.setBackgroundDrawable(new Ornament.Frame(context, Ornament.TILE));
        button.setClickable(true);
        button.setOnTouchListener(new View.OnTouchListener() {
            @Override
            public boolean onTouch(View view, MotionEvent event) {
                sink(view, event);
                return false;
            }
        });
        button.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                action.run();
            }
        });
        return button;
    }

    static final int MATCH = ViewGroup.LayoutParams.MATCH_PARENT;
    static final int WRAP = ViewGroup.LayoutParams.WRAP_CONTENT;
}
