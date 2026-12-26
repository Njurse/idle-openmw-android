package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.view.View;

/**
 * The caption bar of a Morrowind window: the title centred between two engraved gilt rails. Every big
 * panel opens with one, which is what makes them read as the same kind of window.
 *
 * The title is set in small capitals (a taller first letter per word), built from two text sizes
 * because the platform serif has no small-caps feature to ask for.
 */
final class TitleBar extends View {

    private final Paint big = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint small = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint note = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint rail = new Paint();
    private final Paint stud = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path diamond = new Path();
    private final float density;
    private final float size;
    private String[] words = new String[0];
    private String noteText = "";

    TitleBar(Context context, String title, float size) {
        super(context);
        this.size = size;
        density = HudKit.density(context);
        Typeface face = Typeface.create(Typeface.SERIF, Typeface.BOLD);
        big.setTypeface(face);
        big.setColor(Palette.PARCHMENT);
        big.setLetterSpacing(0.06f);
        small.setTypeface(face);
        small.setColor(Palette.PARCHMENT);
        small.setLetterSpacing(0.1f);
        note.setTypeface(Typeface.create(Typeface.SERIF, Typeface.ITALIC));
        note.setTextSize(density * 11f);
        note.setColor(Palette.DISABLED);
        stud.setColor(Palette.GOLD_BRIGHT);
        setTitle(title);
    }

    void setTitle(String title) {
        words = title == null || title.trim().isEmpty() ? new String[0]
                : title.trim().toUpperCase().split("\\s+");
        setContentDescription(title);
        invalidate();
    }

    /** A quiet italic aside after the title ("12 things"). */
    void setNote(String text) {
        noteText = text == null ? "" : text;
        invalidate();
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), Math.round(density * (size + 9f)));
    }

    private void scaleTo(float px) {
        big.setTextSize(px);
        small.setTextSize(px * 0.78f);
    }

    private float titleWidth() {
        float width = 0f;
        for (int i = 0; i < words.length; i++) {
            width += big.measureText(words[i], 0, 1)
                    + small.measureText(words[i], 1, words[i].length());
            if (i > 0) {
                width += big.getTextSize() * 0.34f;
            }
        }
        return width;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        float w = getWidth();
        float mid = getHeight() / 2f;
        scaleTo(density * size);
        float aside = noteText.isEmpty() ? 0f : note.measureText(noteText) + density * 8f;
        float room = w - density * 56f - aside;
        float title = titleWidth();
        if (title > room && title > 0f) {
            scaleTo(density * size * Math.max(0.55f, room / title));
            title = titleWidth();
        }
        float x = (w - title - aside) / 2f;
        float leftEnd = x - density * 9f;
        float rightStart = x + title + aside + density * 9f;
        float base = mid + big.getTextSize() * 0.36f;
        for (int i = 0; i < words.length; i++) {
            if (i > 0) {
                x += big.getTextSize() * 0.34f;
            }
            canvas.drawText(words[i], 0, 1, x, base, big);
            x += big.measureText(words[i], 0, 1);
            canvas.drawText(words[i], 1, words[i].length(), x, base, small);
            x += small.measureText(words[i], 1, words[i].length());
        }
        if (aside > 0f) {
            canvas.drawText(noteText, x + density * 8f, base, note);
        }
        rail(canvas, 0f, leftEnd, mid);
        rail(canvas, rightStart, w, mid);
        drawStud(canvas, leftEnd, mid);
        drawStud(canvas, rightStart, mid);
    }

    /** Three engraved lines, the middle one catching the light. */
    private void rail(Canvas canvas, float x0, float x1, float y) {
        if (x1 - x0 < density * 4f) {
            return;
        }
        float hair = Math.max(1f, density * 0.75f);
        float gap = density * 3f;
        rail.setColor(Palette.withAlpha(Palette.GOLD_DIM, 210));
        canvas.drawRect(x0, y - gap - hair / 2f, x1, y - gap + hair / 2f, rail);
        canvas.drawRect(x0, y + gap - hair / 2f, x1, y + gap + hair / 2f, rail);
        rail.setColor(Palette.GOLD);
        canvas.drawRect(x0, y - hair, x1, y + hair, rail);
    }

    private void drawStud(Canvas canvas, float x, float y) {
        float s = density * 4f;
        diamond.rewind();
        diamond.moveTo(x, y - s);
        diamond.lineTo(x + s, y);
        diamond.lineTo(x, y + s);
        diamond.lineTo(x - s, y);
        diamond.close();
        canvas.drawPath(diamond, stud);
    }
}
