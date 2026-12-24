package is.xyz.idle_openmw;

import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;

/**
 * Line icons for the order buttons, drawn with a Path so the app needs no image resources.
 *
 * Every glyph is designed in a -1..1 box and scaled to `radius`, stroked in one colour with round
 * caps: they read as engraved marks, and one stroke paint restyles all of them (active, pressed,
 * dimmed). An unknown id draws a plain diamond rather than nothing.
 */
final class Glyphs {

    private Glyphs() {
    }

    static void draw(Canvas c, String id, float cx, float cy, float radius, Paint stroke) {
        c.save();
        c.translate(cx, cy);
        c.scale(radius, radius);
        float w = stroke.getStrokeWidth();
        stroke.setStrokeWidth(w / radius);
        stroke.setStyle(Paint.Style.STROKE);
        stroke.setStrokeCap(Paint.Cap.ROUND);
        stroke.setStrokeJoin(Paint.Join.ROUND);
        Path p = new Path();
        switch (id) {
            case "wait": // hourglass
                p.moveTo(-0.6f, -0.9f); p.lineTo(0.6f, -0.9f); p.lineTo(0.6f, -0.6f);
                p.lineTo(0f, 0f); p.lineTo(0.6f, 0.6f); p.lineTo(0.6f, 0.9f);
                p.lineTo(-0.6f, 0.9f); p.lineTo(-0.6f, 0.6f); p.lineTo(0f, 0f);
                p.lineTo(-0.6f, -0.6f); p.close();
                break;
            case "go_town": // house with a door
                p.moveTo(-0.9f, 0.1f); p.lineTo(0f, -0.8f); p.lineTo(0.9f, 0.1f);
                p.moveTo(-0.65f, -0.15f); p.lineTo(-0.65f, 0.85f); p.lineTo(0.65f, 0.85f);
                p.lineTo(0.65f, -0.15f);
                p.moveTo(-0.2f, 0.85f); p.lineTo(-0.2f, 0.3f); p.lineTo(0.2f, 0.3f);
                p.lineTo(0.2f, 0.85f);
                break;
            case "roam": // compass
                p.addCircle(0f, 0f, 0.85f, Path.Direction.CW);
                p.moveTo(0f, -0.55f); p.lineTo(0.22f, 0f); p.lineTo(0f, 0.55f);
                p.lineTo(-0.22f, 0f); p.close();
                break;
            case "talk": // speech bubble
                p.addRoundRect(new RectF(-0.9f, -0.75f, 0.9f, 0.45f), 0.3f, 0.3f,
                        Path.Direction.CW);
                p.moveTo(-0.35f, 0.45f); p.lineTo(-0.45f, 0.9f); p.lineTo(0.05f, 0.45f);
                break;
            case "sneak": // eye
                p.moveTo(-0.95f, 0f); p.quadTo(0f, -0.95f, 0.95f, 0f);
                p.quadTo(0f, 0.95f, -0.95f, 0f);
                p.addCircle(0f, 0f, 0.28f, Path.Direction.CW);
                break;
            case "attack": // crossed blades
                p.moveTo(-0.8f, -0.8f); p.lineTo(0.7f, 0.7f);
                p.moveTo(0.8f, -0.8f); p.lineTo(-0.7f, 0.7f);
                p.moveTo(-0.15f, 0.35f); p.lineTo(0.35f, -0.15f);
                p.moveTo(0.15f, 0.35f); p.lineTo(-0.35f, -0.15f);
                break;
            case "flee": // double chevron, running off
                p.moveTo(-0.8f, -0.7f); p.lineTo(-0.1f, 0f); p.lineTo(-0.8f, 0.7f);
                p.moveTo(0f, -0.7f); p.lineTo(0.7f, 0f); p.lineTo(0f, 0.7f);
                break;
            case "inventory": // satchel
                p.addRoundRect(new RectF(-0.8f, -0.25f, 0.8f, 0.85f), 0.2f, 0.2f,
                        Path.Direction.CW);
                p.moveTo(-0.45f, -0.25f); p.quadTo(0f, -1.1f, 0.45f, -0.25f);
                p.moveTo(-0.12f, 0.15f); p.lineTo(0.12f, 0.15f);
                break;
            case "journal": // open book
                p.moveTo(0f, -0.65f); p.quadTo(-0.45f, -0.85f, -0.9f, -0.65f);
                p.lineTo(-0.9f, 0.65f); p.quadTo(-0.45f, 0.45f, 0f, 0.65f);
                p.quadTo(0.45f, 0.45f, 0.9f, 0.65f); p.lineTo(0.9f, -0.65f);
                p.quadTo(0.45f, -0.85f, 0f, -0.65f);
                p.moveTo(0f, -0.65f); p.lineTo(0f, 0.65f);
                break;
            case "magic": // four-point spark
                p.moveTo(0f, -0.95f); p.quadTo(0.12f, -0.12f, 0.95f, 0f);
                p.quadTo(0.12f, 0.12f, 0f, 0.95f); p.quadTo(-0.12f, 0.12f, -0.95f, 0f);
                p.quadTo(-0.12f, -0.12f, 0f, -0.95f); p.close();
                break;
            case "rest": // crescent moon
                p.moveTo(0.35f, -0.85f);
                p.cubicTo(-0.9f, -0.7f, -0.9f, 0.7f, 0.35f, 0.85f);
                p.cubicTo(-0.3f, 0.45f, -0.3f, -0.45f, 0.35f, -0.85f);
                p.close();
                break;
            case "map": // folded map
                p.moveTo(-0.9f, -0.6f); p.lineTo(-0.3f, -0.8f); p.lineTo(0.3f, -0.6f);
                p.lineTo(0.9f, -0.8f); p.lineTo(0.9f, 0.6f); p.lineTo(0.3f, 0.8f);
                p.lineTo(-0.3f, 0.6f); p.lineTo(-0.9f, 0.8f); p.close();
                p.moveTo(-0.3f, -0.8f); p.lineTo(-0.3f, 0.6f);
                p.moveTo(0.3f, -0.6f); p.lineTo(0.3f, 0.8f);
                break;
            default:
                Path item = ItemGlyphs.path(id);
                if (item != null) {
                    p = item;
                    break;
                }
                p.moveTo(0f, -0.8f); p.lineTo(0.8f, 0f); p.lineTo(0f, 0.8f);
                p.lineTo(-0.8f, 0f); p.close();
                break;
        }
        c.drawPath(p, stroke);
        c.restore();
        stroke.setStrokeWidth(w);
    }
}
