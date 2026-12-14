// Local coordinates run along the spine. The two varieties share a
// skeleton but have different fins, pigmentation and scale patterns.
import { Color } from "rive/color";
import { Gradient, GradientStop, Paint, PaintStyle, StrokeCap } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Vector } from "rive/vector";
import { withAlpha } from "./strings";

function v(x: f64, y: f64): Vector {
    return Vector.xy(<f32>x, <f32>y);
}

// Measure every trailing edge from the same moving cross-section. During
// a sharp turn the short inner rays must travel less than the long tips.
function ray(x: f64, y: f64, slope: f64): Vector {
    return v(x, y - (x + 60) * slope);
}

// Collects filled outlines and writes each contour clockwise. CLI 1.12 and
// later fill a script path only where its contours wind clockwise (y down),
// and the mirrored fins and patches are traced both ways. Clockwise contours
// fill the same under the older non-zero default, so one source builds on
// either CLI.
class Shape {
    private xs: StaticArray<f64> = new StaticArray<f64>(64);
    private ys: StaticArray<f64> = new StaticArray<f64>(64);
    // Where each contour's points start. A contour is its start point
    // followed by (control, control, end) triples.
    private starts: StaticArray<i32> = new StaticArray<i32>(8);
    private count: i32 = 0;
    private contours: i32 = 0;

    reset(): void {
        this.count = 0;
        this.contours = 0;
    }

    private push(p: Vector): void {
        this.xs[this.count] = <f64>p.x;
        this.ys[this.count] = <f64>p.y;
        this.count++;
    }

    moveTo(p: Vector): void {
        this.starts[this.contours] = this.count;
        this.contours++;
        this.push(p);
    }

    cubicTo(a: Vector, b: Vector, end: Vector): void {
        this.push(a);
        this.push(b);
        this.push(end);
    }

    lineTo(end: Vector): void {
        let i = this.count - 1;
        this.push(v(this.xs[i], this.ys[i]));
        this.push(end);
        this.push(end);
    }

    /// Replaces the path's contents with these contours, each closed and
    /// clockwise.
    into(path: Path): void {
        path.reset();
        for (let c = 0; c < this.contours; c++) {
            let first = this.starts[c];
            let last = c + 1 < this.contours ? this.starts[c + 1] - 1 : this.count - 1;
            // The control polygon's signed area has the curve's winding.
            let area = 0.0;
            for (let i = first; i <= last; i++) {
                let j = i < last ? i + 1 : first;
                area += this.xs[i] * this.ys[j] - this.xs[j] * this.ys[i];
            }
            if (area >= 0) {
                path.moveTo(v(this.xs[first], this.ys[first]));
                for (let i = first + 1; i + 2 <= last; i += 3) {
                    path.cubicTo(v(this.xs[i], this.ys[i]), v(this.xs[i + 1], this.ys[i + 1]),
                        v(this.xs[i + 2], this.ys[i + 2]));
                }
            } else {
                path.moveTo(v(this.xs[last], this.ys[last]));
                for (let i = last - 2; i > first; i -= 3) {
                    path.cubicTo(v(this.xs[i + 1], this.ys[i + 1]), v(this.xs[i], this.ys[i]),
                        v(this.xs[i - 1], this.ys[i - 1]));
                }
            }
            path.close();
        }
    }
}

export class Brocade {
    private blue: bool;
    private path: Path = new Path();
    private outline: Path = new Path();
    private shape: Shape = new Shape();
    private brush: Paint = new Paint();
    private body: Paint = new Paint();
    private silk: Paint = new Paint();
    private fan: Paint = new Paint();
    private wash: Paint = new Paint();
    private ivory: Color = Color.rgb(255, 244, 207);
    private ink: Color = Color.rgb(27, 34, 44);
    private pigment: Color = Color.rgb(206, 46, 24);
    private light: Color = Color.rgb(255, 157, 67);

    constructor(blue: bool) {
        this.blue = blue;
        if (blue) {
            this.ivory = Color.rgb(228, 250, 255);
            this.pigment = Color.rgb(24, 89, 140);
            this.light = Color.rgb(125, 217, 227);
        }
        this.brush.cap = StrokeCap.round;
        this.body.style = PaintStyle.fill;
        this.body.gradient = Gradient.linear(v(1, -13), v(-2, 13), [
            GradientStop(0, blue ? Color.rgb(70, 129, 157) : Color.rgb(165, 101, 75)),
            GradientStop(0.24, this.ivory),
            GradientStop(0.46, Color.rgb(255, 253, 237)),
            GradientStop(0.73, blue ? Color.rgb(170, 218, 234) : Color.rgb(245, 216, 183)),
            GradientStop(1, blue ? Color.rgb(29, 84, 119) : Color.rgb(128, 76, 63)),
        ]);
        this.silk.style = PaintStyle.fill;
        this.silk.gradient = Gradient.linear(v(-28, 0), v(-88, 0), [
            GradientStop(0, withAlpha(this.ivory, 223)),
            GradientStop(0.27, withAlpha(this.light, 177)),
            GradientStop(0.58, withAlpha(this.pigment, 138)),
            GradientStop(0.95, withAlpha(this.ivory, 62)),
        ]);
        this.fan.style = PaintStyle.fill;
        this.fan.gradient = Gradient.radial(v(10, 0), 35, [
            GradientStop(0.19, withAlpha(this.ink, 181)),
            GradientStop(0.47, withAlpha(this.light, 141)),
            GradientStop(0.91, withAlpha(this.ivory, 74)),
            GradientStop(1, withAlpha(this.ivory, 26)),
        ]);
        this.wash.style = PaintStyle.fill;
        this.wash.gradient = Gradient.radial(v(5, -6), 26, [
            GradientStop(0, this.light), GradientStop(0.55, this.pigment),
            GradientStop(1, withAlpha(this.ink, 180)),
        ]);
    }

    private fill(r: Renderer, color: Color, alpha: i32): void {
        this.shape.into(this.path);
        this.brush.style = PaintStyle.fill;
        this.brush.color = withAlpha(color, alpha);
        r.drawPath(this.path, this.brush);
    }

    private line(r: Renderer, color: Color, alpha: i32, width: f64): void {
        this.brush.style = PaintStyle.stroke;
        this.brush.thickness = <f32>width;
        this.brush.color = withAlpha(color, alpha);
        r.drawPath(this.path, this.brush);
    }

    // The two lobes open independently. Curved rays share their moving
    // base and pass through the membrane, fanning out at the trailing edge.
    private fin(r: Renderer, a: f64, bend: f64, tail: f64, tip: f64, phase: f64, push: f64): void {
        let p = this.path;
        let sh = this.shape;
        let span = (this.blue ? 21.0 : 17.0) + 3 * Math.sin(phase - a) + 12 * push;
        let end = (this.blue ? -78.0 : -84.0) + a * 4 + 2.4 * Math.cos(phase);
        let slope = (tip - tail) / 23;
        let edge = tail + a * span;
        let mid = tail + a * span * 1.12;
        let root = v(-27, bend - a);
        let shoulder = v(-45, bend + a * 2);
        let fold = ray(-51, mid + 3 * a, slope);
        let crest = v(-60, mid);
        let join = ray(-69, mid - 3 * a, slope);
        let curl = ray(end + 7, edge - a * 4, slope);
        let point = ray(end, edge + 3 * a, slope);
        sh.reset();
        sh.moveTo(root);
        sh.cubicTo(shoulder, fold, crest);
        sh.cubicTo(join, curl, point);
        sh.cubicTo(ray(end + 8, edge - a * 9, slope), ray(-65, tail + a * 10, slope), ray(-58, tail + a * 7, slope));
        sh.cubicTo(ray(-64, tail + a * 6, slope), ray(-68, tail + a * 7, slope), ray(-71, tail + a * 3, slope));
        sh.cubicTo(ray(-53, tail + a * 2, slope), v(-45, bend - a * 3), root);
        sh.into(p);
        r.drawPath(p, this.silk);
        r.save();
        r.clipPath(p);
        p.reset();
        for (let j = 1; j < 8; j++) {
            let f = <f64>j / 8;
            p.moveTo(v(-31, bend + a * (3 * f - 1)));
            p.cubicTo(v(-47, bend + a * 3 * f), ray(-50, tail + a * (span * 1.44 * f + 2), slope),
                ray(-64 + (end + 64) * f, tail + a * (span * f + 1), slope));
        }
        this.line(r, this.ivory, 119, 0.42);
        r.restore();
        // Leave a single tapered stroke along the outer fold.
        sh.reset();
        sh.moveTo(root);
        sh.cubicTo(shoulder, fold, crest);
        sh.cubicTo(join, curl, point);
        sh.cubicTo(ray(end + 6, edge - a * 5, slope), ray(-69, mid - 4 * a, slope), v(-60, mid - 1.3 * a));
        sh.cubicTo(ray(-51, mid + 1.7 * a, slope), shoulder, root);
        this.fill(r, this.ivory, 151);

        // Broad pectoral fan with a scalloped edge and a smaller pelvic fin.
        let y = a * (20 + 3 * Math.sin(phase + a) + 13 * push);
        let sweep = -16 + 4 * Math.cos(phase + a) + 10 * push;
        sh.reset();
        sh.moveTo(v(14, a * 7));
        sh.cubicTo(v(12, a * 16), v(sweep + 12, y + 5 * a), v(sweep, y));
        sh.cubicTo(v(sweep + 5, y - 2 * a), v(sweep - 3, y), v(sweep - 6, y - 3 * a));
        sh.cubicTo(v(-8, a * 15), v(-6, a * 8), v(5, 6 * a));
        sh.into(p);
        r.drawPath(p, this.fan);
        r.save();
        r.clipPath(p);
        p.reset();
        for (let j = 0; j < 6; j++) {
            let n = <f64>j;
            p.moveTo(v(12 - n, 9 * a));
            p.cubicTo(v(9 - n, 15 * a), v(sweep + 15 - 2 * n, y + 2 * a), v(sweep + 6 - 2 * n, y - n * a * 0.58));
        }
        this.line(r, this.ivory, 142, 0.52);
        r.restore();
        sh.reset();
        sh.moveTo(v(-11, bend * 0.24 + 5 * a));
        sh.cubicTo(v(-19, bend * 0.6 + 11 * a), v(-21, bend + 10 * a), v(-32, bend + 11 * a));
        sh.cubicTo(v(-24, bend + 8 * a), v(-25, bend), v(-11, bend * 0.24 + 5 * a));
        this.fill(r, this.ivory, 117);
    }

    draw(r: Renderer, bend: f64, tail: f64, tip: f64, phase: f64, push: f64): void {
        let p = this.path;
        let b = this.outline;
        let sh = this.shape;
        this.fin(r, -1, bend, tail, tip, phase, push);
        this.fin(r, 1, bend, tail, tip, phase, push);
        sh.reset();
        sh.moveTo(v(31, 0));
        sh.cubicTo(v(31, -6), v(19, -11.8), v(8, -12));
        sh.cubicTo(v(-11, -13), v(-22, bend - 2), v(-35, bend - 2));
        sh.lineTo(v(-35, bend + 2));
        sh.cubicTo(v(-22, bend + 2), v(-11, 13), v(8, 12));
        sh.cubicTo(v(19, 11.8), v(31, 6), v(31, 0));
        sh.into(b);
        r.drawPath(b, this.body);
        r.save();
        r.clipPath(b);
        // Broken islands of pigment. The blue fish has a white forehead
        // and dark shoulders, the vermilion fish a split red crown.
        sh.reset();
        if (this.blue) {
            sh.moveTo(v(23, -12));
            sh.cubicTo(v(26, -4), v(17, -8), v(16, -3));
            sh.cubicTo(v(14, 2), v(6, -3), v(7, 5));
            sh.cubicTo(v(8, 10), v(1, 6), v(-3, 14));
            sh.lineTo(v(-16, 9));
            sh.cubicTo(v(-15, 1), v(-3, 5), v(-7, -2));
            sh.cubicTo(v(-10, -9), v(1, -7), v(0, -15));
        } else {
            sh.moveTo(v(27, -2));
            sh.cubicTo(v(22, -9), v(13, -12), v(9, -8));
            sh.cubicTo(v(6, -4), v(17, -5), v(13, 0));
            sh.cubicTo(v(9, 5), v(20, 10), v(22, 6));
            sh.cubicTo(v(27, 3), v(23, 1), v(27, -2));
            sh.moveTo(v(6, -14));
            sh.cubicTo(v(1, -7), v(13, 0), v(4, 2));
            sh.cubicTo(v(-2, 3), v(6, 9), v(-2, 12));
            sh.lineTo(v(-18, 9 + bend * 0.5));
            sh.cubicTo(v(-22, bend - 3), v(-9, 6), v(-12, -4));
            sh.cubicTo(v(-14, -9), v(-5, -6), v(-6, -14));
        }
        sh.into(p);
        r.drawPath(p, this.wash);
        this.brush.feather = 2;
        this.line(r, this.pigment, 123, 1.4);
        this.brush.feather = 0;
        sh.reset();
        sh.moveTo(v(-15, bend * 0.37 - 8));
        sh.cubicTo(v(-13, bend * 0.5 + 1), v(-20, bend * 0.6 - 3), v(-22, bend + 5));
        sh.lineTo(v(-30, bend + 3));
        sh.cubicTo(v(-26, bend - 3), v(-29, bend - 9), v(-15, bend * 0.37 - 8));
        this.fill(r, this.pigment, 203);
        sh.reset();
        sh.moveTo(v(12, 7));
        sh.cubicTo(v(17, 5), v(16, 13), v(9, 12));
        sh.cubicTo(v(4, 11), v(6, 5), v(12, 7));
        sh.moveTo(v(-7, -8));
        sh.cubicTo(v(-3, -6), v(-9, -1), v(-11, -5));
        sh.cubicTo(v(-13, -9), v(-8, -11), v(-7, -8));
        this.fill(r, this.ink, 171);
        this.brush.feather = 1.6;
        this.line(r, this.ink, 105, 0.94);
        this.brush.feather = 0;
        // Staggered scallops wrap around the flank. Only the band
        // facing the moon catches the light on a stroke.
        p.reset();
        for (let row = -2; row <= 2; row++) {
            for (let col = 0; col < 7; col++) {
                let x = 9 - 4.1 * <f64>col - 2 * <f64>(row & 1);
                let y = <f64>row * 3.6 + bend * Math.pow(Math.max(0, -x / 32), 2);
                p.moveTo(v(x, y - 1.8));
                p.cubicTo(v(x - 3, y - 1.2), v(x - 3, y + 1.2), v(x, y + 1.8));
            }
        }
        this.line(r, this.ivory, <i32>(74 + 174 * push), 0.52);
        sh.reset();
        sh.moveTo(v(11, -2));
        sh.cubicTo(v(0, -3), v(-8, bend * 0.5 - 5), v(-23, bend));
        sh.cubicTo(v(-10, bend * 0.6 - 1), v(5, 3), v(11, -2));
        this.fill(r, this.ivory, <i32>(110 + push * 140));
        r.restore();
        for (let i = -1; i <= 1; i += 2) {
            let a = <f64>i;
            p.reset();
            p.moveTo(v(16, a * 4));
            p.cubicTo(v(17, a * 8), v(13, a * 10), v(10, a * 11));
            this.line(r, this.ink, 118, 0.7);
            p.reset();
            p.moveTo(v(29, a * 2));
            p.cubicTo(v(34, a * 3), v(30, a * 8), v(26, a * (10 + Math.sin(phase))));
            this.line(r, this.ivory, 192, 0.63);
            p.reset();
            p.moveTo(v(21.8, a * 7));
            p.lineTo(v(22.7, a * 7));
            this.line(r, this.ink, 244, 3.1);
            this.line(r, this.ivory, 246, 0.95);
        }
    }
}
