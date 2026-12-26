package is.xyz.idle_openmw;

import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.RectF;
import android.graphics.Shader;

/**
 * The stand-in for the character's portrait: a hooded, full-length figure under Red Mountain and the
 * two moons, the way Morrowind's inventory shows the whole body rather than a head.
 *
 * It is designed for a TALL window: the figure takes its size from the width and stands on the bottom
 * edge, and the sky takes whatever height is left. Paths and shaders are rebuilt only when the window
 * or the mood changes; drawing allocates nothing.
 */
final class Wanderer {

    // The figure is drawn in a box 1 tall (0 = top of the hood, 1 = soles), centred on x = 0.
    private static final float[][] CLOAK = {
        { 0.05f, 0.13f }, { 0.17f, 0.17f, 0.205f, 0.26f }, { 0.215f, 0.52f, 0.265f, 0.93f },
        { 0.20f, 0.90f, 0.14f, 0.945f }, { 0.07f, 0.90f, 0f, 0.93f } };
    private static final float[][] TUNIC = {
        { 0.045f, 0.15f }, { 0.115f, 0.19f, 0.105f, 0.32f }, { 0.075f, 0.42f, 0.085f, 0.47f },
        { 0.12f, 0.62f, 0.125f, 0.80f }, { 0.06f, 0.77f, 0f, 0.80f } };
    private static final float[][] HOOD = {
        { 0f, 0f }, { 0.075f, 0.004f, 0.088f, 0.105f }, { 0.095f, 0.16f, 0.045f, 0.185f },
        { 0.02f, 0.20f, 0f, 0.20f } };

    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint sky = new Paint();
    private final Paint ground = new Paint();
    private final Paint glow = new Paint();
    private final Path cloak = new Path();
    private final Path tunic = new Path();
    private final Path hood = new Path();
    private final Path face = new Path();
    private final Path pads = new Path();
    private final Path boots = new Path();
    private final Path blade = new Path();
    private final Path mountain = new Path();
    private final Matrix place = new Matrix();
    private final RectF oval = new RectF();
    private final RectF box = new RectF();
    private int mood = -1;
    private float scale;

    void draw(Canvas canvas, RectF window, int condition) {
        if (!window.equals(box) || condition != mood) {
            box.set(window);
            mood = condition;
            build();
        }
        canvas.drawRect(box, sky);

        float w = box.width();
        // Masser and Secunda
        float moonY = box.top + Math.min(box.height() * 0.17f, w * 0.55f);
        moon(canvas, box.left + w * 0.33f, moonY, w * 0.17f, Palette.argb(170, 84, 58));
        moon(canvas, box.left + w * 0.70f, moonY - w * 0.10f, w * 0.075f, Palette.argb(204, 184, 146));

        paint.setStyle(Paint.Style.FILL);
        // the crater's glow, then the mountain in front of it
        canvas.drawCircle(box.left + w * 0.44f, box.bottom - scale * 1.22f, w * 0.34f, glow);
        paint.setColor(mood == 2 ? Palette.argb(58, 17, 14) : Palette.argb(62, 40, 30));
        canvas.drawPath(mountain, paint);
        canvas.drawRect(box.left, box.bottom - scale * 0.42f, box.right, box.bottom, ground);

        fill(canvas, blade, Palette.argb(150, 136, 108));
        fill(canvas, cloak, Palette.argb(74, 38, 25));
        rim(canvas, cloak, Palette.withAlpha(Palette.GOLD, 150));
        fill(canvas, boots, Palette.argb(70, 49, 27));
        fill(canvas, tunic, Palette.argb(118, 88, 48));
        // belt and buckle
        float cx = box.centerX();
        float top = box.bottom - scale * 1.07f;
        paint.setColor(Palette.argb(40, 27, 15));
        canvas.drawRect(cx - scale * 0.084f, top + scale * 0.455f, cx + scale * 0.084f,
                top + scale * 0.49f, paint);
        canvas.drawRect(cx - scale * 0.004f, top + scale * 0.49f, cx + scale * 0.004f,
                top + scale * 0.785f, paint);
        paint.setColor(Palette.GOLD_BRIGHT);
        canvas.drawRect(cx - scale * 0.018f, top + scale * 0.452f, cx + scale * 0.018f,
                top + scale * 0.493f, paint);
        fill(canvas, pads, Palette.argb(178, 142, 86));
        rim(canvas, pads, Palette.argb(66, 46, 22));
        fill(canvas, hood, Palette.argb(92, 47, 30));
        rim(canvas, hood, Palette.withAlpha(Palette.GOLD_BRIGHT, 170));
        fill(canvas, face, Palette.argb(17, 11, 8));
        // two embers under the hood: a Dunmer's eyes
        paint.setColor(mood == 2 ? Palette.withAlpha(Palette.HEALTH, 130) : Palette.argb(214, 86, 40));
        float eye = scale * 0.0085f;
        canvas.drawCircle(cx - scale * 0.021f, top + scale * 0.098f, eye, paint);
        canvas.drawCircle(cx + scale * 0.021f, top + scale * 0.098f, eye, paint);
    }

    private void fill(Canvas canvas, Path path, int colour) {
        paint.setStyle(Paint.Style.FILL);
        paint.setColor(colour);
        canvas.drawPath(path, paint);
    }

    private void rim(Canvas canvas, Path path, int colour) {
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(Math.max(1f, scale * 0.007f));
        paint.setColor(colour);
        canvas.drawPath(path, paint);
        paint.setStyle(Paint.Style.FILL);
    }

    private void moon(Canvas canvas, float x, float y, float r, int colour) {
        paint.setStyle(Paint.Style.FILL);
        paint.setColor(Palette.withAlpha(colour, 40));
        canvas.drawCircle(x, y, r * 1.35f, paint);
        paint.setColor(Palette.withAlpha(colour, 215));
        canvas.drawCircle(x, y, r, paint);
        paint.setColor(Palette.withAlpha(Palette.EBONY, 60));
        canvas.drawCircle(x - r * 0.3f, y - r * 0.2f, r * 0.24f, paint);
        canvas.drawCircle(x + r * 0.35f, y + r * 0.3f, r * 0.17f, paint);
    }

    private void build() {
        float w = box.width();
        float h = box.height();
        scale = Math.min(w * 1.72f, h * 0.78f);
        int zenith = mood == 2 ? Palette.argb(48, 12, 12) : Palette.argb(38, 28, 30);
        int horizon = mood == 2 ? Palette.argb(168, 44, 24)
                : (mood == 1 ? Palette.argb(170, 96, 30) : Palette.argb(148, 98, 52));
        float skyline = box.bottom - scale * 0.42f;
        sky.setShader(new LinearGradient(0, box.top, 0, skyline, zenith, horizon,
                Shader.TileMode.CLAMP));
        ground.setShader(new LinearGradient(0, skyline, 0, box.bottom, Palette.argb(52, 38, 24),
                Palette.argb(20, 14, 9), Shader.TileMode.CLAMP));

        // the crater stands clear of the hood, so the mountain reads even behind the figure
        float rise = scale * 0.80f;
        float peak = skyline - rise;
        int ember = Palette.argb(226, 92, 34);
        glow.setShader(new RadialGradient(box.left + w * 0.44f, peak, w * 0.34f,
                Palette.withAlpha(ember, 170), Palette.withAlpha(ember, 0), Shader.TileMode.CLAMP));
        mountain.rewind();
        mountain.moveTo(box.left, skyline - rise * 0.52f);
        mountain.lineTo(box.left + w * 0.16f, skyline - rise * 0.70f);
        mountain.lineTo(box.left + w * 0.33f, peak);
        mountain.lineTo(box.left + w * 0.43f, peak + w * 0.045f);
        mountain.lineTo(box.left + w * 0.55f, peak + w * 0.01f);
        mountain.lineTo(box.left + w * 0.74f, skyline - rise * 0.62f);
        mountain.lineTo(box.left + w * 0.86f, skyline - rise * 0.50f);
        mountain.lineTo(box.right, skyline - rise * 0.30f);
        mountain.lineTo(box.right, skyline + 1f);
        mountain.lineTo(box.left, skyline + 1f);
        mountain.close();

        place.setScale(scale, scale);
        place.postTranslate(box.centerX(), box.bottom - scale * 1.07f);
        mirror(cloak, CLOAK);
        mirror(tunic, TUNIC);
        mirror(hood, HOOD);

        face.rewind();
        oval.set(-0.047f, 0.05f, 0.047f, 0.165f);
        face.addOval(oval, Path.Direction.CW);
        face.transform(place);

        pads.rewind();
        for (int side = -1; side <= 1; side += 2) {
            pads.moveTo(side * 0.075f, 0.175f);
            pads.quadTo(side * 0.17f, 0.135f, side * 0.225f, 0.245f);
            pads.quadTo(side * 0.16f, 0.225f, side * 0.10f, 0.262f);
            pads.close();
        }
        pads.transform(place);

        boots.rewind();
        boots.addRect(-0.095f, 0.74f, -0.02f, 1f, Path.Direction.CW);
        boots.addRect(0.02f, 0.74f, 0.095f, 1f, Path.Direction.CW);
        boots.transform(place);

        // a longsword slung across the back: the hilt stands over the right shoulder
        blade.rewind();
        blade.moveTo(0.165f, 0.015f);
        blade.lineTo(0.19f, 0.025f);
        blade.lineTo(0.125f, 0.20f);
        blade.lineTo(0.10f, 0.19f);
        blade.close();
        blade.moveTo(0.10f, 0.085f);
        blade.lineTo(0.215f, 0.128f);
        blade.lineTo(0.207f, 0.15f);
        blade.lineTo(0.092f, 0.107f);
        blade.close();
        blade.transform(place);
    }

    /** Right-hand outline (a start point, then quads), mirrored to close the left side. */
    private void mirror(Path path, float[][] half) {
        path.rewind();
        path.moveTo(half[0][0], half[0][1]);
        for (int i = 1; i < half.length; i++) {
            path.quadTo(half[i][0], half[i][1], half[i][2], half[i][3]);
        }
        for (int i = half.length - 1; i >= 1; i--) {
            float[] to = half[i - 1];
            int n = to.length;
            path.quadTo(-half[i][0], half[i][1], -to[n - 2], to[n - 1]);
        }
        path.close();
        path.transform(place);
    }
}
