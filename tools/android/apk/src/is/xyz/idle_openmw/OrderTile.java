package is.xyz.idle_openmw;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.view.MotionEvent;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.animation.LinearInterpolator;

/**
 * One order button: an engraved glyph over a small label, in a gold-trimmed tile.
 *
 * Three looks: resting, pressed (brighter, instant feedback on touch-down) and ACTIVE (the order the
 * character is carrying out right now, gold-lit), so the dock doubles as a readout of what the
 * character is doing. A slow gold sheen crosses the active tile, a pressed tile sinks, and a given
 * order leaves a brief flash. Only the tile concerned is ever invalidated. The label shrinks to fit rather than ellipsising "Go to Town" on a narrow
 * phone.
 */
final class OrderTile extends View {

    final String id;
    private final String label;
    private final Ornament.Frame frame;
    private final Paint glyph = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final float density;
    private boolean active;
    private boolean pressed;

    private static final int SHEEN_MS = 2500;
    /** The share of the loop the sheen is crossing; the rest is a pause, and draws nothing. */
    private static final float SHEEN_SWEEP = 0.5f;
    private final Paint sheen = new Paint();
    private final Paint glow = new Paint();
    private ValueAnimator sheenLoop;
    private ValueAnimator flashFade;
    private float sheenAt = 1f;
    private float flash;

    OrderTile(Context context, String id, String label) {
        super(context);
        this.id = id;
        this.label = label;
        density = HudKit.density(context);
        frame = new Ornament.Frame(context, Ornament.TILE);
        setBackgroundDrawable(frame);
        glyph.setStrokeWidth(density * 1.7f);
        text.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        text.setTextAlign(Paint.Align.CENTER);
        setClickable(true);
        glow.setColor(Palette.GOLD_BRIGHT);
        restyle();
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldW, int oldH) {
        // a diagonal band about half a tile wide, slid across by translating the canvas
        float band = w * 0.55f;
        int clear = Palette.withAlpha(Palette.GOLD_BRIGHT, 0);
        sheen.setShader(new LinearGradient(0f, 0f, band, band * 0.55f,
                new int[] { clear, Palette.withAlpha(Palette.GOLD_BRIGHT, 95), clear },
                new float[] { 0f, 0.5f, 1f }, Shader.TileMode.CLAMP));
    }

    @Override
    public void onVisibilityAggregated(boolean visible) {
        super.onVisibilityAggregated(visible);
        syncSheen(visible);
    }

    @Override
    protected void onDetachedFromWindow() {
        syncSheen(false);
        if (flashFade != null) {
            flashFade.cancel();
        }
        super.onDetachedFromWindow();
    }

    /** Runs the sheen only while the tile is active AND on screen. */
    private void syncSheen(boolean visible) {
        boolean want = active && visible;
        if (want && sheenLoop == null) {
            sheenLoop = ValueAnimator.ofFloat(0f, 1f);
            sheenLoop.setDuration(SHEEN_MS);
            sheenLoop.setRepeatCount(ValueAnimator.INFINITE);
            sheenLoop.setInterpolator(new LinearInterpolator());
            sheenLoop.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
                @Override
                public void onAnimationUpdate(ValueAnimator a) {
                    float at = Math.min(1f, a.getAnimatedFraction() / SHEEN_SWEEP);
                    if (at != sheenAt) {
                        sheenAt = at;
                        invalidate();
                    }
                }
            });
            sheenLoop.start();
        } else if (!want && sheenLoop != null) {
            sheenLoop.cancel();
            sheenLoop = null;
            sheenAt = 1f;
            invalidate();
        }
    }

    @Override
    public boolean performClick() {
        performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);
        if (flashFade != null) {
            flashFade.cancel();
        }
        flashFade = ValueAnimator.ofFloat(1f, 0f);
        flashFade.setDuration(420);
        flashFade.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
            @Override
            public void onAnimationUpdate(ValueAnimator a) {
                flash = (Float) a.getAnimatedValue();
                invalidate();
            }
        });
        flashFade.start();
        return super.performClick();
    }

    void setActive(boolean value) {
        if (value != active) {
            active = value;
            syncSheen(isShown());
            restyle();
        }
    }

    private void restyle() {
        if (pressed) {
            frame.tint(Palette.argb(112, 82, 40), Palette.argb(70, 52, 26), Palette.GOLD_BRIGHT);
            glyph.setColor(Palette.PARCHMENT);
            text.setColor(Palette.PARCHMENT);
        } else if (active) {
            frame.tint(Palette.argb(96, 70, 30), Palette.argb(58, 40, 18), Palette.GOLD_BRIGHT);
            glyph.setColor(Palette.GOLD_BRIGHT);
            text.setColor(Palette.PARCHMENT);
        } else {
            frame.tint(Palette.argb(52, 41, 24), Palette.argb(30, 23, 14), Palette.GILT);
            glyph.setColor(Palette.TAN);
            text.setColor(Palette.PARCHMENT);
        }
        invalidate();
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        HudKit.sink(this, event);
        int action = event.getActionMasked();
        if (action == MotionEvent.ACTION_DOWN) {
            pressed = true;
            restyle();
        } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
            pressed = false;
            restyle();
        }
        return super.onTouchEvent(event);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        float w = getWidth();
        float h = getHeight();
        float edge = density * 2.5f;
        if (sheenAt > 0f && sheenAt < 1f) {
            canvas.save();
            canvas.clipRect(edge, edge, w - edge, h - edge);
            canvas.translate(-w * 0.75f + sheenAt * w * 1.95f, 0f);
            canvas.drawRect(-w * 2f, 0f, w * 3f, h, sheen);
            canvas.restore();
        }
        if (flash > 0f) {
            glow.setAlpha(Math.round(110 * flash));
            canvas.drawRect(edge, edge, w - edge, h - edge, glow);
        }
        float radius = Math.min(w * 0.22f, h * 0.27f);
        glyph.setStrokeWidth(Math.max(density * 1.6f, radius * 0.12f));
        // cut into the metal: a dark copy one step down, then the lit line
        int lit = glyph.getColor();
        glyph.setColor(Palette.EBONY_DEEP);
        Glyphs.draw(canvas, id, w / 2f, h * 0.39f + density * 1.3f, radius, glyph);
        glyph.setColor(lit);
        Glyphs.draw(canvas, id, w / 2f, h * 0.39f, radius, glyph);

        float size = density * 12f;
        text.setTextSize(size);
        float room = w - density * 14f;
        float needed = text.measureText(label);
        if (needed > room) {
            text.setTextSize(size * room / needed);
        }
        canvas.drawText(label, w / 2f, h - density * 10f, text);
    }
}
