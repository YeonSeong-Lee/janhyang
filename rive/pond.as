// The two fish follow different voices. They only listen: reaching a note
// never triggers another sound or changes the string simulation.
import { Brocade } from "./brocade";
import { Color } from "rive/color";
import { Mat2D } from "rive/mat2d";
import { Paint, PaintStyle, StrokeCap } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Vector } from "rive/vector";
import { skin } from "./skin";
import { withAlpha } from "./strings";

function point(x: f64, y: f64): Vector {
    return Vector.xy(<f32>x, <f32>y);
}

// A stroke starts on an actual note onset, including offbeats. Each
// segment follows the previous one, so a new hit redirects the existing
// bend instead of snapping the fish back to a fixed animation frame.
export class Stroke {
    shoulder: f64 = 0;
    tail: f64 = 0;
    tip: f64 = 0;
    push: f64 = 0;
    private side: f64 = -1;
    private drive: f64 = 0;
    private gap: f64 = 2;
    private width: f64 = 0.105;

    hit(strength: f64): void {
        let gain = Math.min(1, Math.max(0, strength));
        if (gain <= 0) return;
        // Simultaneous echo voices make one stroke, led by the strongest.
        if (this.gap < 0.05) {
            this.drive = Math.max(this.drive, gain);
            return;
        }
        this.side = -this.side;
        this.width = Math.min(0.105, Math.max(0.038, this.gap * 0.24));
        this.drive = gain;
        this.gap = 0;
    }

    advance(dt: f64): void {
        this.gap += dt;
        let k = dt / this.width;
        let follow = 1 - Math.exp(-k * 2.4);
        this.shoulder += (this.side * this.drive - this.shoulder) * follow;
        this.tail += (this.shoulder - this.tail) * (1 - Math.exp(-k * 1.65));
        this.tip += (this.tail - this.tip) * (1 - Math.exp(-k * 1.35));
        this.push += (this.drive - this.push) * follow;
        this.drive *= Math.exp(-k);
    }
}

class Koi {
    x: f64 = 0;
    y: f64 = 0;
    stroke: Stroke = new Stroke();
    private angle: f64;
    private phase: f64;
    private targetX: f64 = 0;
    private targetY: f64 = 0;
    private energy: f64 = 0;
    private attention: f64 = 0;
    private answer: bool;
    private art: Brocade;

    constructor(answer: bool) {
        this.answer = answer;
        this.angle = answer ? -2.6 : -0.68;
        this.phase = answer ? 2.4 : 0;
        this.art = new Brocade(answer);
    }

    resize(w: f64, h: f64, oldW: f64, oldH: f64): void {
        if (oldW > 0 && oldH > 0) {
            this.x *= w / oldW;
            this.y *= h / oldH;
            this.targetX *= w / oldW;
            this.targetY *= h / oldH;
        } else {
            this.x = w * (this.answer ? 0.74 : 0.19);
            this.y = h * (this.answer ? 0.69 : 0.36);
        }
    }

    listen(x: f64, y: f64, strength: f64): void {
        this.targetX = x;
        this.targetY = y;
        this.attention = 1.65;
        this.stroke.hit(0.43 + 0.57 * strength);
        this.energy = Math.max(this.energy, 0.44 + 0.56 * strength);
    }

    advance(dt: f64, t: f64, w: f64, h: f64): void {
        let size = Math.min(w, h);
        this.stroke.advance(dt);
        this.attention -= dt;
        this.energy *= Math.exp(-dt * 1.8);
        let side = this.answer ? -1.0 : 1.0;
        let u = t * 0.32 + (this.answer ? 0.8 : 0);
        let tx = w * (0.5 - side * (0.225 - 0.14 * Math.sin(u)));
        let ty = h * (0.49 - side * (0.12 + 0.13 * Math.sin(1.64 * u)));
        if (this.attention > 0) {
            tx = this.targetX;
            ty = this.targetY;
        }
        // Limit yaw so a second note on the
        // opposite bank bends the swim into a turn, never a mirror flip.
        let dx = tx - this.x;
        let dy = ty - this.y;
        let distance = Math.sqrt(dx * dx + dy * dy) / size;
        if (distance < 0.055) this.attention = 0;
        let delta = Math.atan2(dy, dx) - this.angle;
        delta = Math.atan2(Math.sin(delta), Math.cos(delta));
        let turn = dt * (2.3 + 3.4 * this.energy);
        this.angle += Math.max(-turn, Math.min(turn, delta));
        let speed = (0.045 + Math.min(0.11, distance * 0.35) + 0.34 * this.energy + 0.78 * this.stroke.push)
            * (0.67 + 0.33 * Math.cos(delta));
        this.phase += dt * (3.1 + speed * 9);
        this.x = Math.max(0, Math.min(w, this.x + Math.cos(this.angle) * speed * size * dt));
        this.y = Math.max(0, Math.min(h, this.y + Math.sin(this.angle) * speed * size * dt));
    }

    draw(renderer: Renderer, unit: f64, time: f64): void {
        // A deeper fish loses a little colour. Keep its motion and the
        // notes it follows independent of the decorative paint layer.
        let depth = 0.5 + 0.5 * Math.sin(time * 0.68 + (this.answer ? 3.1 : 0.2));
        let scale = unit * (this.answer ? 0.88 : 0.98) * (1 - 0.055 * depth);
        let heading = this.angle + 0.32 * this.stroke.shoulder;
        let c = <f32>(Math.cos(heading) * scale);
        let s = <f32>(Math.sin(heading) * scale);
        renderer.save();
        renderer.transform(Mat2D(c, s, -s, c, <f32>this.x, <f32>this.y));
        renderer.modulateOpacity(0.95 - depth * 0.18 * (1 - this.energy));
        let bend = 6.4 * Math.sin(this.phase) + 13 * this.stroke.shoulder;
        let tail = bend + 16 * Math.sin(this.phase - 1.35) + 24 * this.stroke.tail;
        let tip = tail + 14 * Math.sin(this.phase - 2.15) + 18 * this.stroke.tip;
        this.art.draw(renderer, bend, tail, tip, this.phase, this.stroke.push);
        renderer.restore();
    }
}

// Reuse a small pool even when a chord answers on all twelve strings.
class Ring {
    x: f64 = 0;
    y: f64 = 0;
    age: f64 = 1;
    strength: f64 = 0;
    answer: bool = false;
}

export class Pond {
    time: f64 = 0;
    private width: f64 = 0;
    private height: f64 = 0;
    private unit: f64 = 1;
    private lead: Koi = new Koi(false);
    private reply: Koi = new Koi(true);
    private rings: Array<Ring> = [];
    private next: i32 = 0;
    private paint: Paint = new Paint();
    private path: Path = new Path();

    constructor() {
        for (let i = 0; i < 16; i++) this.rings.push(new Ring());
        this.paint.style = PaintStyle.stroke;
    }

    resize(w: f64, h: f64): void {
        if (w <= 0 || h <= 0) return;
        if (this.width > 0 && this.height > 0) {
            for (let i = 0; i < this.rings.length; i++) {
                this.rings[i].x *= w / this.width;
                this.rings[i].y *= h / this.height;
            }
        }
        this.lead.resize(w, h, this.width, this.height);
        this.reply.resize(w, h, this.width, this.height);
        this.unit = Math.min(1.75, Math.max(0.7, Math.min(w, h) / 490));
        this.width = w;
        this.height = h;
    }

    listen(x: f64, y: f64, strength: f64, answer: bool): void {
        let ring = this.rings[this.next];
        this.next = (this.next + 1) % this.rings.length;
        ring.x = x;
        ring.y = y;
        ring.age = 0;
        ring.answer = answer;
        ring.strength = strength;
        let fish = answer ? this.reply : this.lead;
        fish.listen(x, y, strength);
        // A single string has no echo. Let the second fish mark the beat
        // softly without taking it away from the last answering string.
        if (!answer) this.reply.stroke.hit(0.16 + 0.18 * strength);
    }

    advance(seconds: f64): void {
        if (this.width <= 0 || this.height <= 0 || seconds <= 0) return;
        for (let i = 0; i < this.rings.length; i++) this.rings[i].age += seconds;
        let remaining = Math.min(seconds, 0.12);
        while (remaining > 0) {
            let dt = Math.min(remaining, 1.0 / 60);
            this.time += dt;
            this.lead.advance(dt, this.time, this.width, this.height);
            this.reply.advance(dt, this.time, this.width, this.height);
            remaining -= dt;
        }
    }

    private lights(renderer: Renderer, unit: f64): void {
        let p = this.path;
        this.paint.style = PaintStyle.stroke;
        this.paint.cap = StrokeCap.round;
        let warm = skin.ink(0.72);
        let cool = skin.ink(0.36);
        for (let i = 0; i < 32; i++) {
            let n = <f64>i;
            let phase = 17.79 * n + this.time * (0.38 + 0.024 * n);
            let x = this.width * (0.5 + 0.48 * Math.sin(31.26 * n + 1.1)) + 6 * Math.sin(phase);
            let y = this.height * (0.45 + 0.39 * Math.sin(45.31 * n)) + 4 * Math.cos(phase);
            let light = 0.5 + 0.5 * Math.cos(phase);
            let tint = i % 3 == 0 ? warm : cool;
            p.reset();
            p.moveTo(point(x, y));
            p.lineTo(point(x + 0.1, y));
            this.paint.thickness = <f32>(unit * (0.8 + light * 1.2));
            this.paint.color = withAlpha(tint, <i32>(26 + 119 * light * light));
            renderer.drawPath(p, this.paint);
        }
    }

    // A pearl per hand-played note on the Play button. A second pearl
    // lights the arc, signalling that the example has become a take.
    drawTake(renderer: Renderer, x: f64, y: f64, count: i32, playing: i32): void {
        this.paint.style = PaintStyle.stroke;
        this.paint.cap = StrokeCap.round;
        for (let i = 0; i < count; i++) {
            let angle = -0.15 - <f64>i * 0.23;
            let px = x + 29 * Math.cos(angle);
            let py = y + 29 * Math.sin(angle);
            let p = this.path;
            p.reset();
            p.moveTo(point(px, py));
            p.lineTo(point(px + 0.01, py));
            this.paint.thickness = i == playing ? 7 : 4.5;
            this.paint.color = i == playing ? skin.ink(1) : withAlpha(Color.rgb(255, 183, 108), count > 1 ? 235 : 105);
            renderer.drawPath(p, this.paint);
        }
    }

    draw(renderer: Renderer): void {
        let unit = this.unit;
        this.lights(renderer, unit);
        this.reply.draw(renderer, unit, this.time);
        this.lead.draw(renderer, unit, this.time);
        let p = this.path;
        for (let i = 0; i < this.rings.length; i++) {
            let ring = this.rings[i];
            let t = ring.age / 0.86;
            if (t >= 1) continue;
            let left = 1 - t;
            let tint = ring.answer ? skin.ink(0.33) : Color.rgb(255, 176, 101);
            let radius = unit * (3 + (38 + 52 * ring.strength) * (1 - left * left));
            let x = ring.x;
            let y = ring.y;
            let k = radius * 0.552285;
            p.reset();
            p.moveTo(point(x + radius, y));
            p.cubicTo(point(x + radius, y + k), point(x + k, y + radius), point(x, y + radius));
            p.cubicTo(point(x - k, y + radius), point(x - radius, y + k), point(x - radius, y));
            p.cubicTo(point(x - radius, y - k), point(x - k, y - radius), point(x, y - radius));
            p.cubicTo(point(x + k, y - radius), point(x + radius, y - k), point(x + radius, y));
            this.paint.color = withAlpha(tint, <i32>(205 * left * left));
            this.paint.thickness = <f32>(0.6 + left * 1.6);
            renderer.drawPath(p, this.paint);
        }
    }
}
