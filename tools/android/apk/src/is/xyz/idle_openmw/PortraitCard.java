package is.xyz.idle_openmw;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.View;

/**
 * The character card: portrait window, name, level and condition.
 *
 * Until the engine exports the real face (kx_ parts, an engine-side job), the window shows a hooded
 * {@link Wanderer} under Red Mountain -- but the card already does what a portrait is FOR: its backdrop shifts
 * from warm to amber to a pulsing red as health falls, using the same thresholds the director acts on
 * (0.5 wounded, 0.25 critical). {@link #setBitmap} swaps the real face in when it exists.
 */
final class PortraitCard extends View {

    private final Ornament.Frame frame;
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint edge = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint name = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint small = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Wanderer wanderer = new Wanderer();
    private final Vignette shadow;
    private final RectF window = new RectF();
    private final float density;
    private float health = 1f;
    private String who = "Nerevarine";
    private Bitmap face;
    private static final String[] CONDITIONS = { "HEALTHY", "WOUNDED", "CRITICAL" };
    private float pulse;
    private ValueAnimator pulser;

    PortraitCard(Context context) {
        super(context);
        density = HudKit.density(context);
        frame = new Ornament.Frame(context, Ornament.PLATE);
        setBackgroundDrawable(frame);
        name.setColor(Palette.PARCHMENT);
        name.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        name.setTextAlign(Paint.Align.CENTER);
        name.setTextSize(density * 12f);
        small.setTextAlign(Paint.Align.CENTER);
        small.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        small.setTextSize(density * 9.5f);
        small.setLetterSpacing(0.14f);
        edge.setStyle(Paint.Style.STROKE);
        edge.setStrokeWidth(density * 1f);
        shadow = new Vignette(Palette.withAlpha(Palette.EBONY_DEEP, 130), density * 12f);
        setClickable(true);
    }

    void setBitmap(Bitmap bitmap) {
        face = bitmap;
        invalidate();
    }

    void setCharacter(String characterName, String level) {
        who = characterName == null || characterName.isEmpty() ? "Nerevarine" : characterName;
        invalidate();
    }

    void setHealth(float fraction) {
        health = Float.isNaN(fraction) ? 0f : Math.max(0f, Math.min(1f, fraction));
        boolean critical = condition() == 2;
        if (critical && pulser == null) {
            pulser = ValueAnimator.ofFloat(0f, 1f);
            pulser.setDuration(1100);
            pulser.setRepeatCount(ValueAnimator.INFINITE);
            pulser.setRepeatMode(ValueAnimator.REVERSE);
            pulser.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
                @Override
                public void onAnimationUpdate(ValueAnimator a) {
                    pulse = (Float) a.getAnimatedValue();
                    invalidate();
                }
            });
            pulser.start();
        } else if (!critical && pulser != null) {
            pulser.cancel();
            pulser = null;
            pulse = 0f;
        }
        invalidate();
    }

    /** 0 healthy, 1 wounded, 2 critical -- the thresholds the director itself uses. */
    int condition() {
        return health <= 0.25f ? 2 : (health <= 0.5f ? 1 : 0);
    }

    String conditionLabel() {
        int c = condition();
        return c == 2 ? "critical" : (c == 1 ? "wounded" : "healthy");
    }

    @Override
    protected void onDetachedFromWindow() {
        if (pulser != null) {
            pulser.cancel();
            pulser = null;
        }
        super.onDetachedFromWindow();
    }

    @Override
    protected void onDraw(Canvas canvas) {
        float w = getWidth();
        float h = getHeight();
        float pad = density * 10f;
        float winBottom = h - density * 48f;
        window.set(pad, pad, w - pad, Math.max(pad + density * 40f, winBottom));

        int c = condition();
        canvas.save();
        canvas.clipRect(window);
        if (face != null) {
            canvas.drawBitmap(face, null, window, null);
        } else {
            wanderer.draw(canvas, window, c);
        }
        if (c == 2) {
            fill.setColor(Palette.withAlpha(Palette.HEALTH, Math.round(30 + 75 * pulse)));
            canvas.drawRect(window, fill);
        }
        shadow.draw(canvas, window.left, window.top, window.right, window.bottom);
        canvas.restore();

        edge.setColor(c == 2 ? Palette.blend(Palette.GILT, Palette.HEALTH, pulse) : Palette.GILT);
        canvas.drawRect(window, edge);

        float cx = w / 2f;
        // The name alone, as large as it fits (it shrinks to 60% rather than ellipsising), then the
        // condition. The level is not repeated here: the stat strip shows it on every screen.
        float room = w - pad * 2f;
        canvas.drawText(fit(who, name, density * 15f, room), cx, winBottom + density * 19f, name);
        small.setColor(c == 2 ? Palette.HEALTH : (c == 1 ? Palette.AMBER : Palette.DISABLED));
        canvas.drawText(fit(CONDITIONS[c], small, density * 10f, room), cx,
                winBottom + density * 34f, small);
    }

    /** Draws at {@code size}, shrinking (to 60%) until it fits; ellipsises only as a last resort. */
    private static String fit(String value, Paint paint, float size, float room) {
        paint.setTextSize(size);
        float min = size * 0.6f;
        while (paint.measureText(value) > room && paint.getTextSize() > min) {
            paint.setTextSize(paint.getTextSize() - 0.5f);
        }
        return clip(value, paint, room);
    }

    private static String clip(String value, Paint paint, float room) {
        if (paint.measureText(value) <= room) {
            return value;
        }
        int n = value.length();
        while (n > 1 && paint.measureText(value, 0, n) + paint.measureText("\u2026") > room) {
            n--;
        }
        return value.substring(0, n) + "\u2026";
    }
}
