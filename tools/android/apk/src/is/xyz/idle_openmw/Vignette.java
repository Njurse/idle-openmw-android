package is.xyz.idle_openmw;

import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Shader;

/**
 * Four soft edge gradients: the burnt rim of a parchment, or the dark falloff around the game view.
 * Shaders are rebuilt only when the box changes, so drawing one costs four rects and no allocation.
 */
final class Vignette {

    private final Paint[] edges = new Paint[4];
    private final int colour;
    private final float depth;
    private float l = Float.NaN;
    private float t;
    private float r;
    private float b;

    Vignette(int colour, float depth) {
        this.colour = colour;
        this.depth = depth;
        for (int i = 0; i < 4; i++) {
            edges[i] = new Paint();
        }
    }

    void draw(Canvas canvas, float left, float top, float right, float bottom) {
        if (left != l || top != t || right != r || bottom != b) {
            l = left;
            t = top;
            r = right;
            b = bottom;
            shade(0, l, 0, l + depth, 0);
            shade(1, 0, t, 0, t + depth);
            shade(2, r, 0, r - depth, 0);
            shade(3, 0, b, 0, b - depth);
        }
        canvas.drawRect(l, t, Math.min(r, l + depth), b, edges[0]);
        canvas.drawRect(l, t, r, Math.min(b, t + depth), edges[1]);
        canvas.drawRect(Math.max(l, r - depth), t, r, b, edges[2]);
        canvas.drawRect(l, Math.max(t, b - depth), r, b, edges[3]);
    }

    private void shade(int i, float x0, float y0, float x1, float y1) {
        edges[i].setShader(new LinearGradient(x0, y0, x1, y1, colour, colour & 0x00FFFFFF,
                Shader.TileMode.CLAMP));
    }
}
