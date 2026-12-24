package is.xyz.idle_openmw;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.view.View;

/**
 * The character card: portrait window, name, level and condition.
 *
 * Until the engine exports the real face (kx_ parts, an engine-side job), the window shows an
 * engraved bust silhouette -- but the card already does what a portrait is FOR: its backdrop shifts
 * from warm to amber to a pulsing red as health falls, using the same thresholds the director acts on
 * (0.5 wounded, 0.25 critical). {@link #setBitmap} swaps the real face in when it exists.
 */
final class PortraitCard extends View {

    private final Ornament.Frame frame;
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint ink = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint name = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint small = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path bust = new Path();
    private final RectF window = new RectF();
    private final float density;
    private float health = 1f;
    private String who = "Nerevarine";
    private String levelText = "";
    private Bitmap face;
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
        ink.setColor(Palette.withAlpha(Palette.TAN, 120));
        setClickable(true);
    }

    void setBitmap(Bitmap bitmap) {
        face = bitmap;
        invalidate();
    }

    void setCharacter(String characterName, String level) {
        who = characterName == null || characterName.isEmpty() ? "Nerevarine" : characterName;
        levelText = level == null ? "" : level;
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
        float winBottom = h - density * 52f;
        window.set(pad, pad, w - pad, Math.max(pad + density * 40f, winBottom));

        int c = condition();
        int top = c == 2 ? blend(Palette.argb(96, 24, 18), Palette.argb(150, 34, 22), pulse)
                : (c == 1 ? Palette.argb(88, 58, 24) : Palette.argb(72, 54, 32));
        int bottom = c == 2 ? Palette.argb(36, 10, 8) : Palette.argb(24, 18, 11);
        fill.setShader(new LinearGradient(0, window.top, 0, window.bottom, top, bottom,
                Shader.TileMode.CLAMP));
        canvas.drawRoundRect(window, density * 2f, density * 2f, fill);

        canvas.save();
        canvas.clipRect(window);
        if (face != null) {
            canvas.drawBitmap(face, null, window, null);
        } else {
            drawBust(canvas);
        }
        canvas.restore();

        Paint edge = new Paint(Paint.ANTI_ALIAS_FLAG);
        edge.setStyle(Paint.Style.STROKE);
        edge.setStrokeWidth(density * 1f);
        edge.setColor(Palette.withAlpha(Palette.GOLD, 190));
        canvas.drawRoundRect(window, density * 2f, density * 2f, edge);

        float cx = w / 2f;
        // Name and level share the first line; the condition gets a line to itself. Both shrink to
        // fit (down to 60%) rather than ellipsising -- a bare "..." was all that was left before.
        String nameLine = levelText.isEmpty() ? who : who + "  \u00B7  " + levelText;
        float room = w - pad * 2f;
        canvas.drawText(fit(nameLine, name, density * 12f, room), cx, winBottom + density * 19f, name);
        small.setColor(c == 2 ? Palette.HEALTH : (c == 1 ? Palette.AMBER : Palette.DISABLED));
        canvas.drawText(fit(conditionLabel().toUpperCase(), small, density * 9.5f, room), cx,
                winBottom + density * 35f, small);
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

    private void drawBust(Canvas canvas) {
        float cx = window.centerX();
        float head = Math.min(window.width(), window.height()) * 0.20f;
        float headY = window.top + window.height() * 0.38f;
        bust.reset();
        bust.addCircle(cx, headY, head, Path.Direction.CW);
        float shoulderTop = headY + head * 1.35f;
        bust.moveTo(cx - window.width() * 0.46f, window.bottom + 2f);
        bust.quadTo(cx - window.width() * 0.44f, shoulderTop, cx, shoulderTop);
        bust.quadTo(cx + window.width() * 0.44f, shoulderTop, cx + window.width() * 0.46f,
                window.bottom + 2f);
        bust.close();
        canvas.drawPath(bust, ink);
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

    private static int blend(int a, int b, float t) {
        int r = Math.round(((a >> 16) & 0xFF) * (1 - t) + ((b >> 16) & 0xFF) * t);
        int g = Math.round(((a >> 8) & 0xFF) * (1 - t) + ((b >> 8) & 0xFF) * t);
        int bl = Math.round((a & 0xFF) * (1 - t) + (b & 0xFF) * t);
        return Palette.argb(r, g, bl);
    }
}
