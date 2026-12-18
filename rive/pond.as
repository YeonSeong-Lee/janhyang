// Live notes steer the koi. During rests they can brush the strings
// themselves, without feeding those notes back into their own steering.
import { Strings, StringLine, withAlpha } from "./strings";
import { Wake } from "./wake";
import { StringContact } from "./contact";
import { Brocade } from "./brocade";
import { Color } from "rive/color";
import { Mat2D } from "rive/mat2d";
import { Paint, PaintStyle, StrokeCap } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Vector } from "rive/vector";
import { skin } from "./skin";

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
    answer: bool;
    private pass: f64 = 0;
    private aimX: f64 = 0;
    private aimY: f64 = 0;
    private voice: i32 = 0;
    touchX: f64 = 0;
    touchY: f64 = 0;
    rest: f64 = 0;
    private art: Brocade;
    wake: Wake;

    constructor(answer: bool) {
        this.answer = answer;
        this.voice = answer ? 2 : 0;
        this.angle = answer ? -2.6 : -0.68;
        this.phase = answer ? 2.4 : 0;
        this.art = new Brocade(answer);
        this.wake = new Wake(answer);
    }

    resize(w: f64, h: f64, oldW: f64, oldH: f64): void {
        this.pass = 0;
        this.wake.reset();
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

    // Swim through a point on a string rather than stopping at it. The
    // turn is still bounded, so a pass can miss or hit another string.
    private aim(strings: Strings, size: f64): void {
        let lines = strings.lines;
        for (let i = 0; i < lines.length; i++) {
            let line = lines[this.voice % lines.length];
            this.voice++;
            if (line.leaving || line.heldPoint >= 0) continue;
            let u = 0.5 + 0.22 * Math.sin(<f64>this.voice * 2.4);
            let x = line.ax + (line.bx - line.ax) * u;
            let y = line.ay + (line.by - line.ay) * u;
            let dx = x - this.x;
            let dy = y - this.y;
            let distance = Math.max(1, Math.sqrt(dx * dx + dy * dy));
            this.aimX = x + size * 0.24 * dx / distance;
            this.aimY = y + size * 0.24 * dy / distance;
            this.pass = Math.min(6, 1.1 + distance / (size * 0.19));
            return;
        }
    }

    advance(dt: f64, t: f64, w: f64, h: f64, strings: Strings?): void {
        let size = Math.min(w, h);
        this.stroke.advance(dt);
        this.rest -= dt;
        this.pass -= dt;
        if (strings == null) this.pass = 0;
        this.attention -= dt;
        this.energy *= Math.exp(-dt * 1.8);
        let side = this.answer ? -1.0 : 1.0;
        let u = t * 0.32 + (this.answer ? 0.8 : 0);
        let tx = w * (0.5 - side * (0.225 - 0.14 * Math.sin(u)));
        let ty = h * (0.49 - side * (0.12 + 0.13 * Math.sin(1.64 * u)));
        if (this.attention > 0) {
            tx = this.targetX;
            ty = this.targetY;
        } else if (strings != null && this.rest <= 0) {
            if (this.pass <= 0) this.aim(strings, size);
            if (this.pass > 0) {
                tx = this.aimX;
                ty = this.aimY;
            }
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
        if (this.pass > 0) speed *= this.answer ? 1.22 : 1.65;
        this.phase += dt * (3.1 + speed * 9);
        this.x = Math.max(0, Math.min(w, this.x + Math.cos(this.angle) * speed * size * dt));
        this.y = Math.max(0, Math.min(h, this.y + Math.sin(this.angle) * speed * size * dt));
        this.wake.advance(dt, this.x, this.y, this.angle, this.phase);
    }

    private bend(): f64 { return 6.4 * Math.sin(this.phase) + 13 * this.stroke.shoulder; }
    private tail(bend: f64): f64 {
        return bend + 16 * Math.sin(this.phase - 1.35) + 24 * this.stroke.tail;
    }

    private scale(unit: f64, time: f64): f64 {
        return unit * (this.answer ? 0.88 : 0.98) * (1 - 0.055 * this.depth(time));
    }

    private depth(time: f64): f64 {
        return 0.5 + 0.5 * Math.sin(time * 0.68 + (this.answer ? 3.1 : 0.2));
    }

    // Use the same pose as Brocade: the shoulder of the vermilion koi
    // and a ray of the blue tail at its widest cross-section.
    contactPoint(unit: f64, time: f64): void {
        let scale = this.scale(unit, time);
        let angle = this.angle + 0.32 * this.stroke.shoulder;
        let x = this.answer ? -60.0 : 7.0;
        let y = this.answer ? this.tail(this.bend()) + 10 : 0.0;
        this.touchX = this.x + scale * (x * Math.cos(angle) - y * Math.sin(angle));
        this.touchY = this.y + scale * (x * Math.sin(angle) + y * Math.cos(angle));
    }

    deflect(strength: f64): void {
        this.pass = 0;
        this.rest = this.answer ? 1.7 : 1.25;
        this.stroke.hit(strength);
    }

    draw(renderer: Renderer, unit: f64, time: f64): void {
        // A deeper fish loses a little colour. Keep its motion and the
        // notes it follows independent of the decorative paint layer.
        let depth = this.depth(time);
        let scale = this.scale(unit, time);
        let heading = this.angle + 0.32 * this.stroke.shoulder;
        let c = <f32>(Math.cos(heading) * scale);
        let s = <f32>(Math.sin(heading) * scale);
        renderer.save();
        renderer.transform(Mat2D(c, s, -s, c, <f32>this.x, <f32>this.y));
        renderer.modulateOpacity(0.95 - depth * 0.18 * (1 - this.energy));
        let bend = this.bend();
        let tail = this.tail(bend);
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
    koi: bool = false;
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
    private contact: StringContact = new StringContact();
    private muted: Array<StringLine> = [];
    private until: Array<f64> = [];
    private nextBeat: f64 = 0;
    // At most one contact is handed to the audio thread per advance.
    hit: bool = false;
    blue: bool = false;
    frequency: f64 = 0;
    gain: f64 = 0;
    hitX: f64 = 0;
    hitY: f64 = 0;
    private replayReady: bool = false;
    private revealAge: f64 = 1;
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

    private ripple(x: f64, y: f64, strength: f64, answer: bool, koi: bool): void {
        let ring = this.rings[this.next];
        this.next = (this.next + 1) % this.rings.length;
        ring.x = x;
        ring.y = y;
        ring.age = 0;
        ring.answer = answer;
        ring.strength = strength;
        ring.koi = koi;
    }

    listen(x: f64, y: f64, strength: f64, answer: bool): void {
        this.ripple(x, y, strength, answer, false);
        let fish = answer ? this.reply : this.lead;
        fish.listen(x, y, strength);
        // A single string has no echo. Let the second fish mark the beat
        // softly without taking it away from the last answering string.
        if (!answer) this.reply.stroke.hit(0.16 + 0.18 * strength);
    }

    private swim(fish: Koi, dt: f64, strings: Strings?): void {
        let test = strings != null && !this.hit && fish.rest <= 0 && this.time >= this.nextBeat;
        if (test) fish.contactPoint(this.unit, this.time - dt);
        fish.advance(dt, this.time, this.width, this.height, strings);
        if (!test || strings == null) return;
        let x = fish.touchX;
        let y = fish.touchY;
        fish.contactPoint(this.unit, this.time);
        let dx = fish.touchX - x;
        let dy = fish.touchY - y;
        let contact = this.contact;
        contact.radius = this.unit * (fish.answer ? 4 : 9);
        contact.find(strings, this.muted, null, x, y, dx, dy);
        let line = contact.line;
        if (line == null || line.heldPoint >= 0 || contact.along < 0.05 || contact.along > 0.95) return;
        let closing = -(dx * contact.nx + dy * contact.ny);
        if (closing <= 0) return;
        let speed = Math.min(1, closing / (dt * Math.min(this.width, this.height) * 0.30));
        let at = strings.pointOn(line, contact.along);
        this.hit = true;
        this.hitX = at.x;
        this.hitY = at.y;
        this.blue = fish.answer;
        this.frequency = line.frequency;
        this.gain = fish.answer ? 0.15 + 0.18 * speed : 0.23 + 0.26 * speed;
        let side = contact.ny * (line.bx - line.ax) - contact.nx * (line.by - line.ay);
        let bend = 4 * contact.along * (1 - contact.along) * Math.min(32, line.length * 0.12);
        line.nudge(contact.along, (side > 0 ? -1 : 1) * bend * this.gain);
        this.ripple(at.x, at.y, this.gain, fish.answer, true);
        fish.deflect(this.gain);
        this.nextBeat = this.time + 0.48;
        this.muted.push(line);
        this.until.push(this.time + 2.4);
    }

    advance(seconds: f64, strings: Strings? = null): void {
        this.hit = false;
        if (this.width <= 0 || this.height <= 0 || seconds <= 0) return;
        for (let i = 0; i < this.rings.length; i++) this.rings[i].age += seconds;
        let remaining = Math.min(seconds, 0.12);
        while (remaining > 0) {
            let dt = Math.min(remaining, 1.0 / 60);
            this.time += dt;
            while (this.until.length > 0 && this.until[0] <= this.time) {
                this.muted.shift();
                this.until.shift();
            }
            this.swim(this.lead, dt, strings);
            this.swim(this.reply, dt, strings);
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
            if (i % 4 == 0) {
                this.paint.thickness = <f32>(unit * (3 + 6 * light));
                this.paint.feather = this.paint.thickness;
                this.paint.color = withAlpha(tint, <i32>(42 * light));
                renderer.drawPath(p, this.paint);
                this.paint.feather = 0;
            }
            this.paint.thickness = <f32>(unit * (0.8 + light * 1.2));
            this.paint.color = withAlpha(tint, <i32>(26 + 119 * light * light));
            renderer.drawPath(p, this.paint);
        }
    }

    private circle(x: f64, y: f64, radius: f64): void {
        let p = this.path;
        let k = radius * 0.552285;
        p.reset();
        p.moveTo(point(x + radius, y));
        p.cubicTo(point(x + radius, y + k), point(x + k, y + radius), point(x, y + radius));
        p.cubicTo(point(x - k, y + radius), point(x - radius, y + k), point(x - radius, y));
        p.cubicTo(point(x - radius, y - k), point(x - k, y - radius), point(x, y - radius));
        p.cubicTo(point(x + k, y - radius), point(x + radius, y - k), point(x + radius, y));
    }

    // One ripple when Play becomes a recording. No repeating idle pulse.
    advanceTake(seconds: f64, count: i32): void {
        let ready = count >= 2;
        if (ready && !this.replayReady) this.revealAge = 0;
        else this.revealAge += Math.max(0, seconds);
        this.replayReady = ready;
    }

    // A pearl per hand-played note on the Play button. A second pearl
    // lights the arc, signalling that the example has become a take.
    drawTake(renderer: Renderer, x: f64, y: f64, count: i32, playing: i32): void {
        this.paint.style = PaintStyle.stroke;
        this.paint.cap = StrokeCap.round;
        let amber = Color.rgb(255, 183, 108);
        if (count >= 2 && this.revealAge < 0.85) {
            let left = 1 - this.revealAge / 0.85;
            this.circle(x, y, 18 + 8 * (1 - left * left));
            this.paint.thickness = <f32>(1 + 1.5 * left);
            this.paint.color = withAlpha(amber, <i32>(240 * left * left));
            renderer.drawPath(this.path, this.paint);
        }
        for (let i = 0; i < count; i++) {
            let angle = -0.41 - <f64>i * 0.211;
            let radius = i == playing ? 32.0 : 29.0;
            let px = x + radius * Math.cos(angle);
            let py = y + radius * Math.sin(angle);
            let p = this.path;
            p.reset();
            p.moveTo(point(px, py));
            p.lineTo(point(px + 0.01, py));
            this.paint.thickness = i == playing ? 7 : 4.5;
            this.paint.color = i == playing ? skin.ink(1) : withAlpha(amber, count > 1 ? 235 : 105);
            renderer.drawPath(p, this.paint);
        }
    }

    draw(renderer: Renderer): void {
        let unit = this.unit;
        this.lights(renderer, unit);
        this.reply.wake.draw(renderer, unit);
        this.lead.wake.draw(renderer, unit);
        this.reply.draw(renderer, unit, this.time);
        this.lead.draw(renderer, unit, this.time);
        let p = this.path;
        for (let i = 0; i < this.rings.length; i++) {
            let ring = this.rings[i];
            let t = ring.age / 0.86;
            if (t >= 1) continue;
            let left = 1 - t;
            let tint = ring.answer ? skin.ink(0.33) : Color.rgb(255, 176, 101);
            if (ring.koi) tint = ring.answer ? Color.rgb(105, 213, 255) : Color.rgb(255, 131, 72);
            let radius = unit * (3 + (38 + 52 * ring.strength) * (1 - left * left));
            let x = ring.x;
            let y = ring.y;
            this.circle(x, y, radius);
            this.paint.color = withAlpha(tint, <i32>(185 * left * left));
            this.paint.thickness = <f32>(0.5 + left);
            renderer.drawPath(p, this.paint);
            if (!ring.koi) continue;
            // Only a fish touching the wire sets off coloured sparks.
            p.reset();
            for (let j = 0; j < 15; j++) {
                let angle = j * 2.39996 + 0.38 * t;
                let r = radius * (0.48 + 0.18 * (j % 5));
                let dx = Math.cos(angle);
                let dy = Math.sin(angle);
                p.moveTo(point(x + r * dx, y + r * dy));
                p.lineTo(point(x + (r + unit * left) * dx, y + (r + unit * left) * dy));
            }
            this.paint.thickness = <f32>(unit * (0.55 + 0.95 * left));
            this.paint.color = withAlpha(tint, <i32>(220 * left * left * Math.min(1, t * 14)));
            renderer.drawPath(p, this.paint);
        }
    }
}
