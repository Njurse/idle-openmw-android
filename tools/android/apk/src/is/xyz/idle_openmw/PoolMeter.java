package is.xyz.idle_openmw;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.view.View;

/**
 * One pool (health, magicka, fatigue): a small-caps label, a percentage, and a slim framed bar.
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

    /** Below this the bar throbs: the same line the director calls critical. */
    private static final float LOW = 0.25f;
    private final Paint gloss = new Paint();
    private final Paint rim = new Paint();
    private final int restLabel;
    private String valueText = "0%";
    private ValueAnimator throb;
    private float throbAt;

    PoolMeter(Context context, String label, int colour) {
        super(context);
        this.label = label.toUpperCase();
        density = HudKit.density(context);
        // The pure pool colours are bar colours: as small type on ebony the blue is about 2.3:1.
        restLabel = colour == Palette.MAGIC ? Palette.TOPIC
                : Palette.blend(colour, Palette.PARCHMENT, 0.4f);
        labelPaint.setColor(restLabel);
        labelPaint.setTextSize(density * 10f);
        labelPaint.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        labelPaint.setLetterSpacing(0.06f);
        valuePaint.setColor(Palette.PARCHMENT);
        valuePaint.setTextSize(density * 11f);
        valuePaint.setTypeface(Typeface.create(Typeface.SERIF, Typeface.NORMAL));
        valuePaint.setTextAlign(Paint.Align.RIGHT);
        track.setColor(Palette.argb(38, 30, 20));
        gloss.setColor(Palette.withAlpha(Palette.PARCHMENT, 60));
        rim.setColor(Palette.GILT);
        rim.setStyle(Paint.Style.STROKE);
        rim.setStrokeWidth(Math.max(1f, density * 0.75f));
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
        valueText = Math.round(v * 100f) + "%";
        syncThrob(isShown());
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

    @Override
    public void onVisibilityAggregated(boolean visible) {
        super.onVisibilityAggregated(visible);
        syncThrob(visible);
    }

    @Override
    protected void onDetachedFromWindow() {
        syncThrob(false);
        super.onDetachedFromWindow();
    }

    private void syncThrob(boolean visible) {
        boolean want = visible && target < LOW;
        if (want && throb == null) {
            throb = ValueAnimator.ofFloat(0f, 1f);
            throb.setDuration(850);
            throb.setRepeatCount(ValueAnimator.INFINITE);
            throb.setRepeatMode(ValueAnimator.REVERSE);
            throb.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
                @Override
                public void onAnimationUpdate(ValueAnimator a) {
                    throbAt = (Float) a.getAnimatedValue();
                    invalidate();
                }
            });
            throb.start();
        } else if (!want && throb != null) {
            throb.cancel();
            throb = null;
            throbAt = 0f;
            invalidate();
        }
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
        labelPaint.setColor(throbAt > 0f
                ? Palette.blend(restLabel, Palette.PARCHMENT, throbAt) : restLabel);
        canvas.drawText(label, 0f, baseline, labelPaint);
        canvas.drawText(valueText, w, baseline, valuePaint);
        float top = density * 18f;
        float bottom = top + density * 7f;
        canvas.drawRect(0f, top, w, bottom, track);
        if (trailing > shown) {
            canvas.drawRect(0f, top, w * trailing, bottom, trail);
        }
        canvas.drawRect(0f, top, w * shown, bottom, fill);
        canvas.drawRect(0f, top, w * shown, top + density * 2.2f, gloss);
        if (throbAt > 0f) {
            trail.setAlpha(Math.round(120 * throbAt));
            canvas.drawRect(0f, top, w * shown, bottom, trail);
            trail.setAlpha(170);
        }
        rim.setColor(throbAt > 0f ? Palette.blend(Palette.GILT, fill.getColor(), throbAt)
                : Palette.GILT);
        canvas.drawRect(0f, top, w, bottom, rim);
    }
}
