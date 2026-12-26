package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.view.View;

/**
 * A section divider in Morrowind's gilt: a hairline that fades toward both ends with a small
 * diamond in the middle. Drawn, not shipped; the HUD carries no image resources.
 */
final class Divider extends View {

    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint stud = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path diamond = new Path();
    private final float density;
    private final int colour;

    Divider(Context context, int colour) {
        super(context);
        this.colour = colour;
        density = HudKit.density(context);
        stud.setColor(Palette.GOLD_BRIGHT);
        line.setStrokeWidth(Math.max(1f, density * 1f));
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        setMeasuredDimension(resolveSize(HudKit.dp(getContext(), 40), widthSpec),
                Math.round(density * 9f));
    }

    @Override
    protected void onDraw(Canvas canvas) {
        float w = getWidth();
        float y = getHeight() / 2f;
        float gap = density * 7f;
        // each half fades out toward its outer end, in a few steps (no shader needed)
        int steps = 6;
        float half = w / 2f - gap;
        for (int i = 0; i < steps; i++) {
            float x0 = half * i / steps;
            float x1 = half * (i + 1) / steps;
            line.setColor(Palette.withAlpha(colour, 40 + (210 * i) / steps));
            canvas.drawLine(x0, y, x1, y, line);
            canvas.drawLine(w - x0, y, w - x1, y, line);
        }
        float s = density * 3.2f;
        float cx = w / 2f;
        diamond.reset();
        diamond.moveTo(cx, y - s);
        diamond.lineTo(cx + s, y);
        diamond.lineTo(cx, y + s);
        diamond.lineTo(cx - s, y);
        diamond.close();
        canvas.drawPath(diamond, stud);
    }
}
