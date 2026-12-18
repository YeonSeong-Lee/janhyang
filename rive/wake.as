// The two banks of a wake spread from the fish's past positions. Sample
// in seconds, not draw calls, so the tail lasts 0.8 s on every display.
import { Color } from "rive/color";
import { Paint, PaintStyle, StrokeCap } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Vector } from "rive/vector";
import { withAlpha } from "./strings";

const INTERVAL: f64 = 1.0 / 30;
const SAMPLES: i32 = 24;
const BAND: i32 = 6;

class Pose {
    x: f64 = 0;
    y: f64 = 0;
    cos: f64 = 1;
    sin: f64 = 0;
    sway: f64 = 0;

    set(x: f64, y: f64, angle: f64, phase: f64): void {
        this.x = x;
        this.y = y;
        this.cos = Math.cos(angle);
        this.sin = Math.sin(angle);
        this.sway = Math.sin(phase - 1.1);
    }
}

export class Wake {
    private poses: Array<Pose> = [];
    private head: Pose = new Pose();
    private next: i32 = 0;
    private elapsed: f64 = 0;
    private lines: Path = new Path();
    private dots: Path = new Path();
    private paint: Paint = new Paint();
    private tint: Color;
    private pearl: Color;
    count: i32 = 0;

    constructor(blue: bool) {
        this.tint = blue ? Color.rgb(100, 213, 248) : Color.rgb(255, 167, 78);
        this.pearl = blue ? Color.rgb(195, 246, 255) : Color.rgb(255, 226, 159);
        this.paint.style = PaintStyle.stroke;
        this.paint.cap = StrokeCap.round;
        for (let i = 0; i < SAMPLES; i++) this.poses.push(new Pose());
    }

    reset(): void {
        this.count = 0;
        this.elapsed = 0;
        this.next = 0;
    }

    // Pond splits advances into steps no longer than 1/60 s. Interpolate
    // at the sample boundary even when refresh and sampling don't coincide.
    advance(dt: f64, x: f64, y: f64, angle: f64, phase: f64): void {
        if (dt <= 0) return;
        this.elapsed += dt;
        if (this.elapsed >= INTERVAL) {
            this.elapsed -= INTERVAL;
            let back = this.elapsed / dt;
            let pose = this.poses[this.next];
            pose.set(x + (this.head.x - x) * back, y + (this.head.y - y) * back, angle, phase);
            this.next = (this.next + 1) % SAMPLES;
            if (this.count < SAMPLES) this.count++;
        }
        this.head.set(x, y, angle, phase);
    }

    draw(renderer: Renderer, unit: f64): void {
        if (this.count < 2) return;
        let p = this.lines;
        let b = this.paint;
        let dots = this.dots;
        let offset = this.elapsed / INTERVAL;
        for (let start = 0; start < this.count; start += BAND) {
            p.reset();
            dots.reset();
            let end = start + BAND < this.count ? start + BAND : this.count;
            // Batch the four filaments by age. The fading outer tips are
            // thin enough to stay distinct from a playable string.
            for (let strand = 0; strand < 4; strand++) {
                let side: f64 = strand % 2 == 0 ? -1 : 1;
                let outer: f64 = strand >= 2 ? 1 : 0;
                for (let i = start; i <= end; i++) {
                    let index = (this.next + SAMPLES - i) % SAMPLES;
                    let pose = i == 0 ? this.head : this.poses[index];
                    let age = i == 0 ? 0.0 : (i - 1 + offset) / SAMPLES;
                    let along = -unit * (9 + 29 * age);
                    let across = unit * (side * (6 + 20 * age + outer * (3 + 14 * age))
                        + (1.3 + 5 * age) * pose.sway);
                    let x = pose.x + pose.cos * along - pose.sin * across;
                    let y = pose.y + pose.sin * along + pose.cos * across;
                    let at = Vector.xy(<f32>x, <f32>y);
                    if (i == start) p.moveTo(at);
                    else p.lineTo(at);
                    if (i > start && (index + strand * 2) % 8 == 0) {
                        let drift = side * unit * (2 + 8 * age);
                        let sx = <f32>(x - drift * pose.sin);
                        let sy = <f32>(y + drift * pose.cos);
                        dots.moveTo(Vector.xy(sx, sy));
                        dots.lineTo(Vector.xy(sx + 0.03, sy));
                    }
                }
            }
            let left = 1 - (start + BAND * 0.5 + offset) / SAMPLES;
            let fade = left * (0.52 + 0.48 * left);
            if (start == 0) {
                b.thickness = <f32>(unit * 4);
                b.color = withAlpha(this.tint, 14);
                renderer.drawPath(p, b);
            }
            b.thickness = <f32>(Math.max(1, unit) * (0.44 + 0.77 * fade));
            b.color = withAlpha(this.tint, <i32>(178 * fade));
            renderer.drawPath(p, b);
            b.thickness = <f32>(unit * (0.8 + 1.18 * fade));
            b.color = withAlpha(this.pearl, <i32>(226 * fade));
            renderer.drawPath(dots, b);
        }
    }
}
