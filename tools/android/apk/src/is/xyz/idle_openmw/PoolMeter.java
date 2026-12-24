package is.xyz.idle_openmw;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.view.View;

/**
 * One pool (health, magicka, fatigue): a small-caps label, a percentage, and a thin line.
 *
 * A loss leaves a pale "trail" on the line that drains away a moment later, so damage is something
 * you SEE happen while glancing at the phone, which is the point of an idle game's HUD. The meter
 * draws its own text (label and value) so a whole pool is one view and one measure pass.
 */
final class PoolMeter extends View {

    private final Paint labelPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint valuePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint track = new Paint();
    private final Paint fill = new Paint();
    private final Paint trail = new Paint();
    private final String label;
    private final float density;
    private float shown;
    private float trailing;
    private float target;
    private ValueAnimator animator;

    PoolMeter(Context context, String label, int colour) {
        super(context);
        this.label = label.toUpperCase();
        density = HudKit.density(context);
        labelPaint.setColor(colour);
        labelPaint.setTextSize(density * 9.5f);
        labelPaint.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        labelPaint.setLetterSpacing(0.14f);
        valuePaint.setColor(Palette.PARCHMENT);
        valuePaint.setTextSize(density * 11f);
        valuePaint.setTypeface(Typeface.create(Typeface.SERIF, Typeface.NORMAL));
        valuePaint.setTextAlign(Paint.Align.RIGHT);
        track.setColor(Palette.withAlpha(Palette.PARCHMENT, 38));
        fill.setColor(colour);
        trail.setColor(Palette.withAlpha(Palette.PARCHMENT, 170));
    }

    void setFraction(float value) {
        float v = Float.isNaN(value) ? 0f : Math.max(0f, Math.min(1f, value));
        if (v == target) {
            return;
        }
        final float from = shown;
        final float to = v;
        final float trailFrom = Math.max(trailing, shown);
        target = v;
        if (animator != null) {
            animator.cancel();
        }
        animator = ValueAnimator.ofFloat(0f, 1f);
        animator.setDuration(700);
        animator.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
            @Override
            public void onAnimationUpdate(ValueAnimator a) {
                float t = (Float) a.getAnimatedValue();
                float quick = Math.min(1f, t * 3.5f);
                shown = from + (to - from) * quick;
                trailing = to < trailFrom ? trailFrom + (to - trailFrom) * t : to;
                invalidate();
            }
        });
        animator.start();
    }

    float getFraction() {
        return target;
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), Math.round(density * 30f));
    }

    @Override
    protected void onDraw(Canvas canvas) {
        int w = getWidth();
        float baseline = density * 11f;
        canvas.drawText(label, 0f, baseline, labelPaint);
        canvas.drawText(Math.round(target * 100f) + "%", w, baseline, valuePaint);
        float top = density * 18f;
        float bottom = top + density * 4f;
        canvas.drawRect(0f, top, w, bottom, track);
        if (trailing > shown) {
            canvas.drawRect(0f, top, w * trailing, bottom, trail);
        }
        canvas.drawRect(0f, top, w * shown, bottom, fill);
    }
}
