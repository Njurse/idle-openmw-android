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
 * The HUD's frames, after Morrowind's own windows: near-black panels in a bevelled metal bar. Drawn
 * rather than shipped as a bitmap. Ornament is rationed: only PLATEs carry corner bosses, and a TILE
 * shows its studs only while it is lit (active, selected, pressed), so gold means something.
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
        private final float density;
        private final int weight;
        /** SCROLL only: the papyrus grain and the scorched rim. */
        private Paint grain;
        private Vignette burn;
        private boolean hollow;
        private boolean lit;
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
            density = d;
            line.setStyle(Paint.Style.STROKE);
            shade.setStyle(Paint.Style.STROKE);
            flourish.setStyle(Paint.Style.STROKE);
            inner.setStyle(Paint.Style.STROKE);
            inner.setColor(Palette.withAlpha(Palette.GOLD_DIM, 200));
            inner.setStrokeWidth(Math.max(1f, d * 0.75f));
            stud.setColor(Palette.GOLD_BRIGHT);
            if (weight == PLATE) {
                outer = d * 4f;
                inset = d * 7f;
                studSize = d * 4.5f;
                inner.setColor(Palette.withAlpha(Palette.GOLD_DIM, 120));
            } else if (weight == TILE) {
                outer = d * 1.25f;
                inset = d * 3.5f;
                studSize = d * 2.5f;
                fillTop = Palette.argb(52, 41, 24);
                fillBottom = Palette.argb(30, 23, 14);
                outerColour = Palette.GILT;
            } else if (weight == SCROLL) {
                outer = d * 1.75f;
                inset = d * 4f;
                studSize = d * 2.5f;
                fillTop = Palette.PAPYRUS_LIGHT;
                fillBottom = Palette.argb(214, 184, 128);
                outerColour = Palette.GOLD_DIM;
                inner.setColor(Palette.withAlpha(Palette.INK, 150));
                stud.setColor(Palette.GOLD_DIM);
                grain = new Paint();
                grain.setShader(Palette.Papyrus.speckleShader());
                burn = new Vignette(Palette.withAlpha(Palette.argb(96, 52, 14), 120), d * 14f);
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
            lit = outerStroke == Palette.GOLD_BRIGHT;
            lastHeight = -1;
            invalidateSelf();
        }

        /** The frame alone, nothing inside it: for laying over the game view. */
        Frame hollow() {
            hollow = true;
            return this;
        }

        @Override
        public void draw(Canvas canvas) {
            Rect b = getBounds();
            if (b.height() != lastHeight) {
                lastHeight = b.height();
                fill.setShader(new LinearGradient(0, b.top, 0, b.bottom, fillTop, fillBottom,
                        Shader.TileMode.CLAMP));
            }
            if (!hollow) {
                canvas.drawRect(b, fill);
            }
            if (weight == PLATE) {
                drawPlate(canvas, b);
                return;
            }
            if (grain != null) {
                canvas.drawRect(b, grain);
                burn.draw(canvas, b.left, b.top, b.right, b.bottom);
            }
            float half = outer / 2f;
            canvas.drawRect(b.left + half, b.top + half, b.right - half, b.bottom - half, line);
            if (weight == WELL) {
                return;
            }
            float i = inset;
            drawShade(canvas, b);
            if (weight == TILE && !lit) {
                return;
            }
            canvas.drawRect(b.left + i, b.top + i, b.right - i, b.bottom - i, inner);
            drawStud(canvas, b.left + i, b.top + i);
            drawStud(canvas, b.right - i, b.top + i);
            drawStud(canvas, b.left + i, b.bottom - i);
            drawStud(canvas, b.right - i, b.bottom - i);
        }

        /**
         * A soft inner shadow just inside the outer line of a scroll, and a raised bevel on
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
            shade.setColor(Palette.withAlpha(Palette.INK, 55));
            float o = outer + width / 2f;
            canvas.drawRect(b.left + o, b.top + o, b.right - o, b.bottom - o, shade);
        }

        /**
         * The thick window border: a rounded metal bar (dark, worn gilt, a bright ridge, worn gilt,
         * dark), an inner hairline, and a square boss with a cut diamond over each corner joint.
         */
        private void drawPlate(Canvas canvas, Rect b) {
            band(canvas, b, 0f, outer, Palette.argb(70, 48, 18));
            band(canvas, b, density * 0.75f, density * 2.5f, Palette.GILT);
            band(canvas, b, density * 1.25f, density * 1.1f, Palette.GOLD_BRIGHT);
            band(canvas, b, outer, density * 1f, Palette.EBONY_DEEP);
            if (!hollow) {
                canvas.drawRect(b.left + inset, b.top + inset, b.right - inset, b.bottom - inset,
                        inner);
            }
            float s = density * 10f;
            boss(canvas, b.left, b.top, s);
            boss(canvas, b.right - s, b.top, s);
            boss(canvas, b.left, b.bottom - s, s);
            boss(canvas, b.right - s, b.bottom - s, s);
        }

        /** One rectangular stroke of the given width whose outer edge sits `from` px in from b. */
        private void band(Canvas canvas, Rect b, float from, float width, int colour) {
            flourish.setStrokeWidth(width);
            flourish.setColor(colour);
            float o = from + width / 2f;
            canvas.drawRect(b.left + o, b.top + o, b.right - o, b.bottom - o, flourish);
        }

        private void boss(Canvas canvas, float x, float y, float s) {
            shade.setStyle(Paint.Style.FILL);
            shade.setColor(Palette.EBONY_DEEP);
            canvas.drawRect(x, y, x + s, y + s, shade);
            shade.setColor(Palette.GILT);
            float o = density * 0.75f;
            canvas.drawRect(x + o, y + o, x + s - o, y + s - o, shade);
            shade.setColor(Palette.argb(58, 39, 15));
            o = density * 2f;
            canvas.drawRect(x + o, y + o, x + s - o, y + s - o, shade);
            shade.setStyle(Paint.Style.STROKE);
            drawStud(canvas, x + s / 2f, y + s / 2f, density * 2.9f);
        }

        private void drawStud(Canvas canvas, float x, float y) {
            drawStud(canvas, x, y, studSize);
        }

        private void drawStud(Canvas canvas, float x, float y, float studSize) {
            diamond.rewind();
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
            return hollow ? PixelFormat.TRANSLUCENT : PixelFormat.OPAQUE;
        }
    }
}
