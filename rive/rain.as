import { Color } from "rive/color";
import { Gradient, GradientStop, Paint, PaintStyle, StrokeCap } from "rive/paint";
import { Mat2D } from "rive/mat2d";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Vector } from "rive/vector";
import { Strings, StringLine } from "./strings";

// Seconds to form a drop, then to fall an entire screen from rest.
const FORM: f64 = 0.36;
const FALL: f64 = 1.5;
const RADIUS: f64 = 7.5;
const LANES: StaticArray<f64> = [0.50, 0.24, 0.76, 0.39, 0.91, 0.50, 0.09, 0.69];
// Each strike returns part of the normal speed and loses some speed to friction.
const RESTITUTION: f64 = 0.56;
const TANGENT_RETENTION: f64 = 0.78;
const VISCOSITY: f64 = 0.8;
const DRIP_DELAY: f64 = 0.34;

// Sweep the bead's circular outline against the live polyline. A face and
// its round ends return the first contact and the normal pointing at the bead.
class Contact {
    line: StringLine? = null;
    along: f64 = 0;
    fraction: f64 = 1;
    nx: f64 = 0;
    ny: f64 = -1;

    private record(line: StringLine, along: f64, fraction: f64, nx: f64, ny: f64): void {
        this.line = line;
        this.along = along;
        this.fraction = fraction;
        this.nx = nx;
        this.ny = ny;
    }

    private end(line: StringLine, along: f64, ox: f64, oy: f64, dx: f64, dy: f64, move2: f64): void {
        let approach = ox * dx + oy * dy;
        if (approach >= 0) return;
        let gap = ox * ox + oy * oy - RADIUS * RADIUS;
        let discriminant = approach * approach - move2 * gap;
        if (discriminant < 0) return;
        let time = Math.max(0, (-approach - Math.sqrt(discriminant)) / move2);
        if (time > this.fraction) return;
        let nx = ox + time * dx;
        let ny = oy + time * dy;
        let length = Math.sqrt(nx * nx + ny * ny);
        if (length > 0.00001) this.record(line, along, time, nx / length, ny / length);
    }

    private face(line: StringLine, p: i32, pieces: i32, sx: f64, sy: f64,
        ox: f64, oy: f64, dx: f64, dy: f64): void {
        let length = Math.sqrt(sx * sx + sy * sy);
        if (length < 0.00001) return;
        let nx = -sy / length;
        let ny = sx / length;
        let travel = dx * nx + dy * ny;
        if (travel > 0) {
            nx = -nx;
            ny = -ny;
            travel = -travel;
        }
        let distance = ox * nx + oy * ny;
        if (travel >= -0.000001 || distance < 0) return;
        let time = Math.max(0, (RADIUS - distance) / travel);
        if (time > this.fraction) return;
        let u = ((ox + dx * time) * sx + (oy + dy * time) * sy) / (length * length);
        if (u >= 0 && u <= 1) this.record(line, (<f64>(p - 1) + u) / <f64>pieces, time, nx, ny);
    }

    find(strings: Strings, drained: Array<StringLine>, separating: StringLine?,
        x: f64, y: f64, dx: f64, dy: f64): void {
        this.line = null;
        this.fraction = 1;
        let move2 = dx * dx + dy * dy;
        if (move2 < 0.00000001) return;
        let left = Math.min(x, x + dx) - RADIUS;
        let right = Math.max(x, x + dx) + RADIUS;
        let top = Math.min(y, y + dy) - RADIUS;
        let bottom = Math.max(y, y + dy) + RADIUS;
        for (let i = 0; i < strings.lines.length; i++) {
            let line = strings.lines[i];
            if (line.leaving || line == separating || drained.indexOf(line) >= 0) continue;
            let spanX = line.bx - line.ax;
            let spanY = line.by - line.ay;
            let pieces = line.awake ? line.pieces : 1;
            let ax = line.ax;
            let ay = line.ay;
            for (let p = 1; p <= pieces; p++) {
                let along = <f64>p / <f64>pieces;
                let aside = line.awake ? line.now[p] / line.length : 0;
                let bx = line.ax + spanX * along - spanY * aside;
                let by = line.ay + spanY * along + spanX * aside;
                if (left <= Math.max(ax, bx) && right >= Math.min(ax, bx) &&
                    top <= Math.max(ay, by) && bottom >= Math.min(ay, by)) {
                    this.face(line, p, pieces, bx - ax, by - ay, x - ax, y - ay, dx, dy);
                    if (p == 1) this.end(line, 0, x - ax, y - ay, dx, dy, move2);
                    this.end(line, along, x - bx, y - by, dx, dy, move2);
                }
                ax = bx;
                ay = by;
            }
        }
    }
}

export class Rain {
    playing: bool = false;
    // Published for older players that observe the first contact of each drop.
    caught: i32 = 0;
    streak: i32 = 0;
    // True for exactly the advance that rang the string.
    hit: bool = false;
    impacts: i32 = 0;
    frequency: f64 = 0;
    gain: f64 = 0;
    hitX: f64 = 0;
    hitY: f64 = 0;
    private flash: f64 = 0;
    private squash: f64 = 0;
    private pending: f64 = 0;
    private lane: i32 = 0;
    private laneX: f64 = 0.5;
    private forming: f64 = FORM;
    x: f64 = 0;
    y: f64 = 0;
    private vx: f64 = 0;
    private vy: f64 = 0;
    private support: StringLine? = null;
    private lastBounce: StringLine? = null;
    private nx: f64 = 0;
    private ny: f64 = -1;
    private side: f64 = -1;
    private along: f64 = 0;
    private landedAt: f64 = 0;
    private speed: f64 = 0;
    private contactAge: f64 = 0;
    // Local unit tangent and the length represented by a unit change in along.
    private tx: f64 = 0;
    private ty: f64 = 0;
    private arc: f64 = 1;
    private counted: bool = false;
    // Once a bead has rolled or dripped off a wire it can pass beneath it.
    private drained: Array<StringLine> = [];
    private contact: Contact = new Contact();
    private circle: Path = new Path();
    private trace: Path = new Path();
    private fill: Paint = new Paint();
    private shine: Paint = new Paint();
    private glint: Paint = new Paint();

    constructor() {
        let ball = this.circle;
        let k: f32 = 0.552285;
        ball.moveTo(Vector.xy(1, 0));
        ball.cubicTo(Vector.xy(1, k), Vector.xy(k, 1), Vector.xy(0, 1));
        ball.cubicTo(Vector.xy(-k, 1), Vector.xy(-1, k), Vector.xy(-1, 0));
        ball.cubicTo(Vector.xy(-1, -k), Vector.xy(-k, -1), Vector.xy(0, -1));
        ball.cubicTo(Vector.xy(k, -1), Vector.xy(1, -k), Vector.xy(1, 0));
        ball.close();
        this.fill.gradient = Gradient.radial(Vector.xy(-0.32, -0.42), 1.55, [
            GradientStop(0, Color.rgb(231, 251, 255)),
            GradientStop(0.32, Color.rgba(153, 218, 247, 248)),
            GradientStop(0.70, Color.rgba(54, 123, 178, 232)),
            GradientStop(0.88, Color.rgb(109, 203, 237)),
            GradientStop(1, Color.rgb(205, 247, 255)),
        ]);
        this.shine.color = Color.rgba(253, 255, 255, 245);
        this.glint.style = PaintStyle.stroke;
        this.glint.cap = StrokeCap.round;
        this.glint.thickness = 2.5;
        this.glint.color = Color.rgba(184, 236, 255, 205);
    }

    start(firstX: f64): void {
        this.playing = true;
        this.caught = 0;
        this.streak = 0;
        this.hit = false;
        this.impacts = 0;
        this.frequency = 0;
        this.gain = 0;
        this.pending = 0;
        this.lane = 0;
        this.form(Math.min(Math.max(firstX, 0), 1));
    }

    private form(laneX: f64): void {
        this.laneX = laneX;
        this.forming = FORM;
        this.vx = 0;
        this.vy = 0;
        this.support = null;
        this.lastBounce = null;
        this.counted = false;
        this.flash = 0;
        this.squash = 0;
        this.drained.length = 0;
    }

    // A supported bead can no longer use the old collision normal.
    // Reform it in the same lane without clearing the player's streak.
    reframe(): void {
        if (!this.playing) return;
        this.hit = false;
        this.pending = 0;
        this.form(this.laneX);
    }

    stop(): void {
        this.playing = false;
        this.hit = false;
        this.support = null;
        this.lastBounce = null;
        this.drained.length = 0;
        this.contact.line = null;
    }

    private tangent(line: StringLine, strings: Strings): void {
        let lo = Math.max(0, this.along - 0.035);
        let hi = Math.min(1, this.along + 0.035);
        let a = strings.pointOn(line, lo);
        let b = strings.pointOn(line, hi);
        let dx = <f64>(b.x - a.x);
        let dy = <f64>(b.y - a.y);
        let length = Math.max(0.00001, Math.sqrt(dx * dx + dy * dy));
        this.tx = dx / length;
        this.ty = dy / length;
        this.arc = length / (hi - lo);
    }

    private strike(line: StringLine, strings: Strings, gravity: f64): void {
        this.along = this.contact.along;
        this.tangent(line, strings);
        this.nx = this.contact.nx;
        this.ny = this.contact.ny;
        let closing = Math.max(0, -(this.vx * this.nx + this.vy * this.ny));
        let strength = Math.min(1, closing / (gravity * FALL));
        this.gain = 0.10 + 0.80 * strength;
        this.squash = 0.08 + 0.28 * strength;
        let at = strings.pointOn(line, this.along);
        this.hitX = at.x;
        this.hitY = at.y;
        this.x = at.x + RADIUS * this.nx;
        this.y = at.y + RADIUS * this.ny;
        this.flash = 1;
        this.hit = true;
        this.impacts++;
        this.frequency = line.frequency;
        this.side = this.ny * this.tx - this.nx * this.ty < 0 ? -1 : 1;
        // A taut wire yields most in the middle and stays fixed at its pins.
        let compliance = 4 * this.along * (1 - this.along);
        line.nudge(this.along, -this.side * this.gain * compliance * Math.min(line.length * 0.12, 35));
        if (!this.counted) {
            this.counted = true;
            this.caught++;
            this.streak++;
        }
        // Resolve the normal impulse separately from tangential friction. If
        // the next hop would rise less than a bead radius, wet the wire and roll.
        let rebound = closing * RESTITUTION;
        if (rebound * rebound >= 2 * gravity * RADIUS) {
            this.vx = TANGENT_RETENTION * (this.vx + closing * this.nx) + rebound * this.nx;
            this.vy = TANGENT_RETENTION * (this.vy + closing * this.ny) + rebound * this.ny;
            this.support = null;
            this.lastBounce = line;
            // A new flight can now reach a wire the bead previously rolled off.
            this.drained.length = 0;
        } else {
            this.speed = TANGENT_RETENTION * (this.vx * this.tx + this.vy * this.ty);
            this.vx = this.tx * this.speed;
            this.vy = this.ty * this.speed;
            this.contactAge = 0;
            this.landedAt = this.along;
            this.support = line;
            this.lastBounce = null;
            this.drained.push(line);
        }
    }

    private slide(line: StringLine, dt: f64, gravity: f64, strings: Strings): f64 {
        this.contactAge += dt;
        this.tangent(line, strings);
        let from = strings.pointOn(line, this.along);
        let offsetX = -this.side * this.ty * RADIUS;
        let offsetY = this.side * this.tx * RADIUS;
        let next = (this.speed + gravity * this.ty * dt) / (1 + VISCOSITY * dt);
        let along = this.along + (this.speed + next) * 0.5 * dt / this.arc;
        this.speed = next;
        this.along = Math.min(1, Math.max(0, along));
        let at = strings.pointOn(line, this.along);
        this.vx = this.tx * next;
        this.vy = this.ty * next;
        this.contact.find(strings, this.drained, null, from.x + offsetX, from.y + offsetY, at.x - from.x, at.y - from.y);
        let crossing = this.contact.line;
        if (crossing != null) {
            this.strike(crossing, strings, gravity);
            return dt * this.contact.fraction;
        }
        this.x = at.x + offsetX;
        this.y = at.y + offsetY;
        let atEnd = along <= 0 || along >= 1;
        let settled = this.contactAge >= DRIP_DELAY && Math.abs(this.ty) < 0.10 && Math.abs(next) < gravity * 0.08;
        if (atEnd || settled) this.support = null;
        return dt;
    }

    private fall(dt: f64, gravity: f64, strings: Strings): f64 {
        let dx = this.vx * dt;
        let dy = (this.vy + 0.5 * gravity * dt) * dt;
        // Ignore only the wire we're leaving, and only on the outward arc.
        if (dx * this.nx + dy * this.ny < 0) this.lastBounce = null;
        this.contact.find(strings, this.drained, this.lastBounce, this.x, this.y, dx, dy);
        let line = this.contact.line;
        if (line != null) {
            let elapsed = dt * this.contact.fraction;
            this.vy += gravity * elapsed;
            this.strike(line, strings, gravity);
            return elapsed;
        }
        this.x += dx;
        this.y += dy;
        this.vy += gravity * dt;
        return dt;
    }

    advance(seconds: f64, width: f64, height: f64, strings: Strings): void {
        this.hit = false;
        if (!this.playing || seconds <= 0 || width <= 0 || height <= 0) return;
        // A suspended scene resumes the visible drop, never a backlog of hits.
        let remaining = Math.min(seconds + this.pending, 0.1);
        this.pending = 0;
        let gravity = 2 * height / (FALL * FALL);
        while (remaining > 0.000001) {
            let dt = Math.min(remaining, 1.0 / 60);
            remaining -= dt;
            if (this.forming > 0) {
                let used = Math.min(this.forming, dt);
                this.forming -= used;
                this.x = this.laneX * width;
                this.y = Math.min(RADIUS, height) * (1 - this.forming / FORM);
                dt -= used;
                if (dt <= 0) continue;
            }
            let line = this.support;
            let used: f64;
            if (line != null && strings.keeps(line)) used = this.slide(line, dt, gravity, strings);
            else {
                this.support = null;
                used = this.fall(dt, gravity, strings);
            }
            if (this.hit) {
                // Publish every strike to audio, even when two wires are less
                // than a display frame apart. Carry the unused time forward.
                this.pending = remaining + dt - used;
                break;
            }
            this.squash *= Math.exp(-used * 19);
            this.flash = Math.max(0, this.flash - used / 0.28);
            if (this.y >= height + RADIUS || this.x < -RADIUS || this.x > width + RADIUS) {
                if (!this.counted) this.streak = 0;
                this.lane = (this.lane + 1) % LANES.length;
                this.form(LANES[this.lane]);
            }
        }
    }

    draw(renderer: Renderer, width: f64, height: f64, strings: Strings): void {
        if (!this.playing || width <= 0 || height <= 0) return;
        let forming = <f32>(1 - this.forming / FORM);
        if (forming <= 0) return;
        let radius = RADIUS * forming;
        let x = this.forming > 0 ? width * this.laneX : this.x;
        let y = this.forming > 0 ? Math.min(RADIUS, height) * forming : this.y;
        let line = this.support;
        let struck = this.lastBounce;
        let ringX = this.hitX;
        let ringY = this.hitY;
        if (line != null) {
            // Drawing has just stepped the vibrating string. Seat the bead
            // on that visible shape, even between advances.
            let at = strings.pointOn(line, this.along);
            x = at.x - this.side * this.ty * radius;
            y = at.y + this.side * this.tx * radius;
            // A short wet highlight follows the wire the bead has traversed.
            let trace = Math.min(Math.abs(this.along - this.landedAt), 18 / line.length);
            let start = this.along - (this.speed < 0 ? -trace : trace);
            start = Math.min(1, Math.max(0, start));
            let path = this.trace;
            path.reset();
            path.moveTo(strings.pointOn(line, start));
            for (let i = 1; i <= 4; i++) {
                path.lineTo(strings.pointOn(line, start + (this.along - start) * <f64>i / 4));
            }
            renderer.drawPath(path, this.glint);
        } else if (struck != null && this.flash > 0.82) {
            // The wave takes its first steps between impact and drawing.
            // Follow its deflection at contact, then lift away within 50 ms.
            let at = strings.pointOn(struck, this.along);
            let contact = (this.flash - 0.82) / 0.18;
            let dx = (at.x - this.hitX) * contact;
            let dy = (at.y - this.hitY) * contact;
            x += dx;
            y += dy;
            ringX += dx;
            ringY += dy;
        }
        if (this.flash > 0) {
            let at = Vector.xy(<f32>ringX, <f32>ringY);
            strings.drawGrip(renderer, at, 5 + (1 - this.flash) * 20, this.flash * (0.5 + this.gain));
        }
        // Flatten along the contact normal for an instant. Keep the area
        // constant and the contact edge on the wire as the glass springs back.
        let normal = 1 - this.squash;
        let tangent = 1 / normal;
        let delta = normal - tangent;
        let shear = <f32>(radius * delta * this.nx * this.ny);
        renderer.save();
        renderer.transform(Mat2D(<f32>(radius * (tangent + delta * this.nx * this.nx)), shear,
            shear, <f32>(radius * (tangent + delta * this.ny * this.ny)),
            <f32>(x - this.nx * radius * this.squash), <f32>(y - this.ny * radius * this.squash)));
        renderer.drawPath(this.circle, this.fill);
        renderer.transform(Mat2D(0.21, -0.06, 0.04, 0.15, -0.35, -0.45));
        renderer.drawPath(this.circle, this.shine);
        renderer.restore();
    }
}
