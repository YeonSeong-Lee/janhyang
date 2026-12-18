// The visible surface is elastic. The circular collision radius stays fixed
// so the pitches, timing and path of the performance are independent of it.
import { Color } from "rive/color";
import { Gradient, GradientStop, Paint, PaintStyle, StrokeCap } from "rive/paint";
import { Mat2D } from "rive/mat2d";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Vector } from "rive/vector";
import { skin } from "./skin";
import { smooth, withAlpha } from "./strings";

// Fraction compressed along the surface normal. One short overshoot,
// a smaller second compression, then a quiet return to a sphere.
export function compression(age: f64, gain: f64): f64 {
    if (age >= 0.45) return 0;
    // Let the wire yield before peak compression. Keep enough squash on
    // the first frame for a fast rebound to read even at 30 Hz.
    let contact = 0.54 + 0.46 * smooth(age / 0.018);
    let rebound = Math.max(0, age - 0.018);
    return (0.10 + 0.36 * gain) * contact * Math.exp(-10.5 * rebound) * Math.cos(38 * rebound);
}

export class Droplet {
    private circle: Path = new Path();
    private crescent: Path = new Path();
    private fill: Paint = new Paint();
    private rim: Paint = new Paint();
    private shine: Paint = new Paint();
    private mist: Paint = new Paint();
    private sprayTrail: Path = new Path();
    private bridge: Path = new Path();
    private water: Paint = new Paint();
    private palette: i32 = -1;

    constructor() {
        let ball = this.circle;
        let k: f32 = 0.552285;
        ball.moveTo(Vector.xy(1, 0));
        ball.cubicTo(Vector.xy(1, k), Vector.xy(k, 1), Vector.xy(0, 1));
        ball.cubicTo(Vector.xy(-k, 1), Vector.xy(-1, k), Vector.xy(-1, 0));
        ball.cubicTo(Vector.xy(-1, -k), Vector.xy(-k, -1), Vector.xy(0, -1));
        ball.cubicTo(Vector.xy(k, -1), Vector.xy(1, -k), Vector.xy(1, 0));
        ball.close();
        // A second, inverted image of the light inside the lower edge.
        let arc = this.crescent;
        arc.moveTo(Vector.xy(-0.42, 0.70));
        arc.cubicTo(Vector.xy(0.01, 0.82), Vector.xy(0.57, 0.46), Vector.xy(0.78, 0.10));
        arc.cubicTo(Vector.xy(0.70, 0.72), Vector.xy(0.12, 1.02), Vector.xy(-0.42, 0.70));
        arc.close();
        let path = this.bridge;
        path.moveTo(Vector.xy(-1, 0));
        path.cubicTo(Vector.xy(-0.22, 0.12), Vector.xy(-0.21, 0.42), Vector.xy(-0.88, 0.85));
        path.lineTo(Vector.xy(0.88, 0.85));
        path.cubicTo(Vector.xy(0.21, 0.42), Vector.xy(0.22, 0.12), Vector.xy(1, 0));
        path.close();
        this.shine.color = Color.rgba(255, 255, 255, 248);
        this.rim.style = PaintStyle.stroke;
        this.rim.thickness = 0.093;
        this.mist.style = PaintStyle.stroke;
        this.mist.cap = StrokeCap.round;
    }

    private light(): void {
        if (this.palette == skin.id) return;
        this.palette = skin.id;
        let white = Color.rgb(238, 254, 255);
        let tint = Color.lerp(skin.ink(0.31), white, 0.45);
        this.water.color = withAlpha(tint, 192);
        this.rim.color = withAlpha(tint, 224);
        // Light through a clear drop concentrates on the side opposite
        // the reflection. Leave the middle translucent against the pond.
        this.fill.gradient = Gradient.radial(Vector.xy(0.31, 0.62), 1.77, [
            GradientStop(0, white),
            GradientStop(0.22, withAlpha(tint, 230)),
            GradientStop(0.43, withAlpha(skin.ink(0.13), 165)),
            GradientStop(0.63, Color.rgba(9, 30, 53, 172)),
            GradientStop(0.84, withAlpha(tint, 190)),
            GradientStop(1, white),
        ]);
    }

    // A wet contact narrows to a neck as the drop lifts off. Its ends
    // stay attached to the moving wire and the lower half of the bead.
    neck(renderer: Renderer, x: f64, y: f64, dx: f64, dy: f64, radius: f64): void {
        let gap = Math.sqrt(dx * dx + dy * dy);
        if (gap <= radius * 0.5 || gap >= radius * 2.2) return;
        this.light();
        let width = radius * 0.65 * (1 - smooth((gap / radius - 1) / 1.2));
        renderer.save();
        renderer.transform(Mat2D(<f32>(-dy * width / gap), <f32>(dx * width / gap),
            <f32>dx, <f32>dy, <f32>x, <f32>y));
        renderer.drawPath(this.bridge, this.water);
        renderer.restore();
    }

    // A few beads shear off on the faster impacts. They leave along the
    // normal, fan out along the tangent, then fall under screen gravity.
    // No secondary collisions, scoring or audio.
    spray(renderer: Renderer, x: f64, y: f64, nx: f64, ny: f64,
        age: f64, gain: f64, gravity: f64): void {
        if (gain <= 0.23 || age >= 0.30) return;
        let amount = smooth((gain - 0.23) / 0.21);
        let speed = Math.sqrt(gravity * 32) * (0.64 + 0.72 * amount);
        for (let i = 0; i < 7; i++) {
            let n = <f64>i;
            let side = i % 2 == 0 ? -1.0 : 1.0;
            let life = 0.30 - n * 0.025;
            if (age >= life) continue;
            let t = age / life;
            let across = side * speed * (0.47 + n * 0.16);
            let up = speed * (1.19 - n * 0.15);
            let vx = nx * up - ny * across;
            let vy = ny * up + nx * across;
            let px = x + vx * age;
            let py = y + (vy + 0.5 * gravity * age) * age;
            let trail = 0.009 * (1 - t);
            let r = (1.64 - n * 0.16) * amount * (1 - t * t);
            if (r < 0.25) continue;
            let trace = this.sprayTrail;
            trace.reset();
            trace.moveTo(Vector.xy(<f32>px, <f32>py));
            trace.lineTo(Vector.xy(<f32>(px - vx * trail), <f32>(py - (vy + gravity * age) * trail)));
            this.mist.thickness = <f32>(1.5 * r);
            this.mist.color = withAlpha(skin.ink(0.31), <i32>(185 * (1 - t)));
            renderer.drawPath(trace, this.mist);
            renderer.save();
            renderer.transform(Mat2D(<f32>r, 0, 0, <f32>r, <f32>px, <f32>py));
            renderer.drawPath(this.circle, this.shine);
            renderer.restore();
        }
    }

    draw(renderer: Renderer, x: f64, y: f64, radius: f64,
        nx: f64, ny: f64, squash: f64): void {
        this.light();
        // Reciprocal axes conserve projected area. The symmetric matrix
        // keeps the sky reflection upright as the surface tilts.
        let normal = 1 - squash;
        let tangent = 1 / normal;
        let delta = normal - tangent;
        let shear = <f32>(radius * delta * nx * ny);
        renderer.save();
        renderer.transform(Mat2D(<f32>(radius * (tangent + delta * nx * nx)), shear,
            shear, <f32>(radius * (tangent + delta * ny * ny)), <f32>x, <f32>y));
        renderer.drawPath(this.circle, this.fill);
        renderer.drawPath(this.circle, this.rim);
        renderer.drawPath(this.crescent, this.shine);
        renderer.save();
        renderer.transform(Mat2D(0.29, -0.15, 0.08, 0.16, -0.28, -0.54));
        renderer.drawPath(this.circle, this.shine);
        renderer.restore();
        renderer.transform(Mat2D(0.095, 0, 0, 0.095, -0.65, -0.16));
        renderer.drawPath(this.circle, this.shine);
        renderer.restore();
    }
}
