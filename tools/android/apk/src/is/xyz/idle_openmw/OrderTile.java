package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.view.MotionEvent;
import android.view.View;

/**
 * One order button: an engraved glyph over a small label, in a gold-trimmed tile.
 *
 * Three looks: resting, pressed (brighter, instant feedback on touch-down) and ACTIVE (the order the
 * character is carrying out right now, gold-lit), so the dock doubles as a readout of what the
 * character is doing. The label shrinks to fit rather than ellipsising "Go to Town" on a narrow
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
        restyle();
    }

    void setActive(boolean value) {
        if (value != active) {
            active = value;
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
            frame.tint(Palette.argb(52, 41, 24), Palette.argb(30, 23, 14), Palette.GOLD);
            glyph.setColor(Palette.TAN);
            text.setColor(Palette.TAN);
        }
        invalidate();
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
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
        float radius = Math.min(w * 0.19f, h * 0.27f);
        glyph.setStrokeWidth(Math.max(density * 1.5f, radius * 0.11f));
        Glyphs.draw(canvas, id, w / 2f, h * 0.40f, radius, glyph);

        float size = density * 11f;
        text.setTextSize(size);
        float room = w - density * 14f;
        float needed = text.measureText(label);
        if (needed > room) {
            text.setTextSize(size * room / needed);
        }
        canvas.drawText(label, w / 2f, h - density * 11f, text);
    }
}
