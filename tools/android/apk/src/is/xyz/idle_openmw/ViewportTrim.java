package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.Rect;
import android.graphics.drawable.Drawable;

/**
 * The game window's gilt frame, drawn OVER the game so the corner bosses are whole, with a crest at
 * the top centre: the Moon-and-Star, the Nerevarine's own sign.
 */
final class ViewportTrim extends Drawable {

    private final Ornament.Frame frame;
    private final Paint ink = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path sign = new Path();
    private final Path moon = new Path();
    private final Path bite = new Path();
    private final RectF oval = new RectF();
    private final float d;

    ViewportTrim(Context context) {
        d = HudKit.density(context);
        frame = new Ornament.Frame(context, Ornament.PLATE).hollow();
        // crescent, open to the right, with a four-point star in its mouth; unit = dp, centred on 0,0
        moon.addCircle(-0.6f * d, 0f, 6.6f * d, Path.Direction.CW);
        bite.addCircle(2.4f * d, 0f, 5.6f * d, Path.Direction.CW);
        moon.op(bite, Path.Op.DIFFERENCE);
        star(2.6f * d, 0f, 4.1f * d);
        sign.addPath(moon);
    }

    private void star(float x, float y, float r) {
        float k = r * 0.22f;
        sign.moveTo(x, y - r);
        sign.lineTo(x + k, y - k);
        sign.lineTo(x + r, y);
        sign.lineTo(x + k, y + k);
        sign.lineTo(x, y + r);
        sign.lineTo(x - k, y + k);
        sign.lineTo(x - r, y);
        sign.lineTo(x - k, y - k);
        sign.close();
    }

    @Override
    protected void onBoundsChange(Rect bounds) {
        frame.setBounds(bounds);
    }

    @Override
    public void draw(Canvas canvas) {
        frame.draw(canvas);
        Rect b = getBounds();
        float cx = b.exactCenterX();
        float cy = b.top + d * 13f;

        // wings: two tapering gilt rails running out from the medallion along the frame
        ink.setStyle(Paint.Style.FILL);
        for (int i = 0; i < 3; i++) {
            float half = d * (58f - i * 14f);
            float y = b.top + d * (5f + i * 3f);
            ink.setColor(Palette.withAlpha(i == 1 ? Palette.GOLD_BRIGHT : Palette.GOLD, 235 - i * 45));
            canvas.drawRect(cx - half, y, cx + half, y + d * 1.4f, ink);
        }
        float r = d * 12f;
        ink.setColor(Palette.EBONY_DEEP);
        canvas.drawCircle(cx, cy, r + d * 1.2f, ink);
        ink.setColor(Palette.EBONY_EDGE);
        canvas.drawCircle(cx, cy, r, ink);
        ink.setStyle(Paint.Style.STROKE);
        ink.setStrokeWidth(d * 1.6f);
        ink.setColor(Palette.GOLD);
        canvas.drawCircle(cx, cy, r - d * 0.6f, ink);
        // a highlight on the upper left of the rim, as if lit from there
        ink.setColor(Palette.GOLD_BRIGHT);
        oval.set(cx - r + d * 0.6f, cy - r + d * 0.6f, cx + r - d * 0.6f, cy + r - d * 0.6f);
        canvas.drawArc(oval, 165f, 120f, false, ink);
        ink.setStyle(Paint.Style.FILL);
        canvas.save();
        canvas.translate(cx, cy);
        canvas.drawPath(sign, ink);
        canvas.restore();
    }

    @Override
    public void setAlpha(int alpha) {
    }

    @Override
    public void setColorFilter(ColorFilter filter) {
    }

    @Override
    public int getOpacity() {
        return PixelFormat.TRANSLUCENT;
    }
}
