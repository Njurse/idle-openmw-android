package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.view.MotionEvent;
import android.view.View;

/**
 * One cell of the inventory screen: an engraved glyph over a name, in a gold-trimmed tile.
 * The pack grid and the worn-slot strip both use it, so a thing looks the same wherever it is.
 *
 * Looks: resting, pressed (brighter, on touch-down), SELECTED (the gold-lit "active" look from
 * docs/hud-design.md) and DIM (a bare slot, or something that cannot be worn). Two marks, both
 * explained in the detail bar: a gold diamond (top right) for "worn", and an amber one (top left)
 * for "you chose this, the character will not swap it".
 */
final class GearTile extends View {

    private final Ornament.Frame frame;
    private final Paint glyph = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint title = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint sub = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint mark = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path diamond = new Path();
    private final float density;

    private String glyphId = "";
    private String titleText = "";
    private String subText = "";
    private boolean selected;
    private boolean pressed;
    private boolean dim;
    private boolean worn;
    private boolean pinned;

    GearTile(Context context) {
        super(context);
        density = HudKit.density(context);
        frame = new Ornament.Frame(context, Ornament.TILE);
        setBackgroundDrawable(frame);
        title.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        title.setTextAlign(Paint.Align.CENTER);
        sub.setTypeface(Typeface.create(Typeface.SERIF, Typeface.ITALIC));
        sub.setTextAlign(Paint.Align.CENTER);
        setClickable(true);
        restyle();
    }

    void set(String glyphId, String title, String sub, boolean worn, boolean pinned, boolean dim) {
        this.glyphId = glyphId;
        this.titleText = title;
        this.subText = sub;
        this.worn = worn;
        this.pinned = pinned;
        this.dim = dim;
        restyle();
    }

    void setPicked(boolean value) {
        if (value != selected) {
            selected = value;
            restyle();
        }
    }

    private void restyle() {
        if (pressed) {
            frame.tint(Palette.argb(112, 82, 40), Palette.argb(70, 52, 26), Palette.GOLD_BRIGHT);
            glyph.setColor(Palette.PARCHMENT);
            title.setColor(Palette.PARCHMENT);
        } else if (selected) {
            frame.tint(Palette.argb(96, 70, 30), Palette.argb(58, 40, 18), Palette.GOLD_BRIGHT);
            glyph.setColor(Palette.GOLD_BRIGHT);
            title.setColor(Palette.PARCHMENT);
        } else if (dim) {
            frame.tint(Palette.argb(36, 30, 18), Palette.argb(22, 17, 10),
                    Palette.withAlpha(Palette.GOLD, 110));
            glyph.setColor(Palette.withAlpha(Palette.TAN, 120));
            title.setColor(Palette.DISABLED);
        } else {
            frame.tint(Palette.argb(52, 41, 24), Palette.argb(30, 23, 14), Palette.GILT);
            glyph.setColor(Palette.TAN);
            title.setColor(Palette.TAN);
        }
        sub.setColor(Palette.DISABLED);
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

    private void drawDiamond(Canvas canvas, float x, float y, float r, boolean filled) {
        diamond.reset();
        diamond.moveTo(x, y - r);
        diamond.lineTo(x + r, y);
        diamond.lineTo(x, y + r);
        diamond.lineTo(x - r, y);
        diamond.close();
        mark.setStyle(filled ? Paint.Style.FILL : Paint.Style.STROKE);
        mark.setStrokeWidth(density * 1.2f);
        canvas.drawPath(diamond, mark);
    }

    private void fit(Paint paint, String text, float size, float room) {
        paint.setTextSize(size);
        float needed = paint.measureText(text);
        if (needed > room) {
            paint.setTextSize(size * room / needed);
        }
    }

    @Override
    protected void onDraw(Canvas canvas) {
        float w = getWidth();
        float h = getHeight();
        float radius = Math.min(w * 0.19f, h * 0.24f);
        glyph.setStrokeWidth(Math.max(density * 1.4f, radius * 0.11f));
        Glyphs.draw(canvas, glyphId, w / 2f, h * 0.33f, radius, glyph);

        float room = w - density * 10f;
        fit(title, titleText, density * 10.5f, room);
        canvas.drawText(titleText, w / 2f, h - density * (subText.isEmpty() ? 9f : 17f), title);
        if (!subText.isEmpty()) {
            fit(sub, subText, density * 9f, room);
            canvas.drawText(subText, w / 2f, h - density * 7f, sub);
        }

        if (worn) {
            mark.setColor(Palette.GOLD_BRIGHT);
            drawDiamond(canvas, w - density * 10f, density * 10f, density * 4.2f, true);
        }
        // Drawn whether or not something is worn: a pinned bare slot still says "they keep this".
        if (pinned) {
            mark.setColor(Palette.AMBER);
            drawDiamond(canvas, density * 10f, density * 10f, density * 4.2f, false);
        }
    }
}
