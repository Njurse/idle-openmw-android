package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.Shader;
import android.graphics.drawable.Drawable;

/**
 * The HUD's frames: ebony fill, a gold outer line, a dim inner hairline and diamond studs at the
 * corners -- the worn gilt trim of Morrowind's own windows, drawn rather than shipped as a bitmap.
 *
 * Four weights so the screen has a hierarchy (SCROLL is the parchment variant for text): PLATE for the big panels (viewport, order panel),
 * TILE for buttons, WELL for inset readouts (the activity ticker, the debug drawer).
 */
final class Ornament {

    static final int PLATE = 0;
    static final int TILE = 1;
    static final int WELL = 2;
    /** Papyrus fill with dark ink trim: the in-game dialogue window's scroll, for text-heavy panels. */
    static final int SCROLL = 3;

    private Ornament() {
    }

    static final class Frame extends Drawable {

        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint inner = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint stud = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint shade = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint flourish = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path diamond = new Path();
        private final int weight;
        private final float outer;
        private final float inset;
        private final float studSize;
        private int lastHeight = -1;
        private int fillTop = Palette.EBONY_EDGE;
        private int fillBottom = Palette.EBONY;
        private int outerColour = Palette.GOLD;

        Frame(Context context, int weight) {
            this.weight = weight;
            float d = HudKit.density(context);
            line.setStyle(Paint.Style.STROKE);
            shade.setStyle(Paint.Style.STROKE);
            flourish.setStyle(Paint.Style.STROKE);
            inner.setStyle(Paint.Style.STROKE);
            inner.setColor(Palette.withAlpha(Palette.GOLD_DIM, 200));
            inner.setStrokeWidth(Math.max(1f, d * 0.75f));
            stud.setColor(Palette.GOLD_BRIGHT);
            if (weight == PLATE) {
                outer = d * 2.5f;
                inset = d * 5f;
                studSize = d * 4.5f;
            } else if (weight == TILE) {
                outer = d * 1.25f;
                inset = d * 3.5f;
                studSize = d * 2.5f;
                fillTop = Palette.argb(52, 41, 24);
                fillBottom = Palette.argb(30, 23, 14);
            } else if (weight == SCROLL) {
                outer = d * 1.75f;
                inset = d * 4f;
                studSize = d * 2.5f;
                fillTop = Palette.PAPYRUS_LIGHT;
                fillBottom = Palette.argb(214, 184, 128);
                outerColour = Palette.GOLD_DIM;
                inner.setColor(Palette.withAlpha(Palette.INK, 150));
                stud.setColor(Palette.GOLD_DIM);
            } else {
                outer = d * 1.25f;
                inset = 0f;
                studSize = 0f;
                fillTop = Palette.EBONY_DEEP;
                fillBottom = Palette.EBONY_DEEP;
                outerColour = Palette.withAlpha(Palette.GOLD, 150);
            }
            line.setStrokeWidth(outer);
            line.setColor(outerColour);
        }

        /** The tile's resting/active/pressed colouring, without changing its geometry. */
        void tint(int top, int bottom, int outerStroke) {
            fillTop = top;
            fillBottom = bottom;
            line.setColor(outerStroke);
            lastHeight = -1;
            invalidateSelf();
        }

        @Override
        public void draw(Canvas canvas) {
            Rect b = getBounds();
            if (b.height() != lastHeight) {
                lastHeight = b.height();
                fill.setShader(new LinearGradient(0, b.top, 0, b.bottom, fillTop, fillBottom,
                        Shader.TileMode.CLAMP));
            }
            canvas.drawRect(b, fill);
            float half = outer / 2f;
            canvas.drawRect(b.left + half, b.top + half, b.right - half, b.bottom - half, line);
            if (weight == WELL) {
                return;
            }
            float i = inset;
            drawShade(canvas, b);
            canvas.drawRect(b.left + i, b.top + i, b.right - i, b.bottom - i, inner);
            if (weight == PLATE) {
                drawFlourish(canvas, b);
            }
            drawStud(canvas, b.left + i, b.top + i);
            drawStud(canvas, b.right - i, b.top + i);
            drawStud(canvas, b.left + i, b.bottom - i);
            drawStud(canvas, b.right - i, b.bottom - i);
        }

        /**
         * A soft inner shadow just inside the outer line (plates and scrolls), and a raised bevel on
         * tiles: light on the top and left edges, dark on the bottom and right.
         */
        private void drawShade(Canvas canvas, Rect b) {
            float d = studSize > 0 ? studSize / 2.5f : 1f;
            if (weight == TILE) {
                float o = outer + d * 0.5f;
                shade.setStrokeWidth(Math.max(1f, d * 0.9f));
                shade.setColor(Palette.withAlpha(Palette.GOLD_BRIGHT, 70));
                canvas.drawLine(b.left + o, b.top + o, b.right - o, b.top + o, shade);
                canvas.drawLine(b.left + o, b.top + o, b.left + o, b.bottom - o, shade);
                shade.setColor(Palette.withAlpha(Palette.EBONY_DEEP, 150));
                canvas.drawLine(b.left + o, b.bottom - o, b.right - o, b.bottom - o, shade);
                canvas.drawLine(b.right - o, b.top + o, b.right - o, b.bottom - o, shade);
                return;
            }
            float width = d * 3f;
            shade.setStrokeWidth(width);
            shade.setColor(weight == SCROLL ? Palette.withAlpha(Palette.INK, 55)
                    : Palette.withAlpha(Palette.EBONY_DEEP, 120));
            float o = outer + width / 2f;
            canvas.drawRect(b.left + o, b.top + o, b.right - o, b.bottom - o, shade);
        }

        /** Short gilt ticks running out from each corner stud along the frame: the corner flourish. */
        private void drawFlourish(Canvas canvas, Rect b) {
            float i = inset;
            float len = studSize * 3.2f;
            flourish.setStrokeWidth(Math.max(1f, studSize / 4.5f));
            flourish.setColor(Palette.withAlpha(Palette.GOLD_BRIGHT, 190));
            float l = b.left + i, t = b.top + i, r = b.right - i, bt = b.bottom - i;
            float g = studSize * 1.4f;
            canvas.drawLine(l + g, t, l + g + len, t, flourish);
            canvas.drawLine(l, t + g, l, t + g + len, flourish);
            canvas.drawLine(r - g, t, r - g - len, t, flourish);
            canvas.drawLine(r, t + g, r, t + g + len, flourish);
            canvas.drawLine(l + g, bt, l + g + len, bt, flourish);
            canvas.drawLine(l, bt - g, l, bt - g - len, flourish);
            canvas.drawLine(r - g, bt, r - g - len, bt, flourish);
            canvas.drawLine(r, bt - g, r, bt - g - len, flourish);
        }

        private void drawStud(Canvas canvas, float x, float y) {
            diamond.reset();
            diamond.moveTo(x, y - studSize);
            diamond.lineTo(x + studSize, y);
            diamond.lineTo(x, y + studSize);
            diamond.lineTo(x - studSize, y);
            diamond.close();
            canvas.drawPath(diamond, stud);
        }

        @Override
        public void setAlpha(int alpha) {
        }

        @Override
        public void setColorFilter(ColorFilter filter) {
        }

        @Override
        public int getOpacity() {
            return PixelFormat.OPAQUE;
        }
    }
}
