// Echoes: a note sends a ripple out from its string, and a string the ripple
// reaches rings in answer.
import { Strings, StringLine, Struck, PULL_LIMIT, STRING_STEP } from "./strings";

/// How fast a ripple runs, in scene heights a second. It is the speed of the
/// water as drawn: sim.wgsl's wave covers half a texel a step, and the
/// surface is 360 texels tall (medium.as).
export const RIPPLE_SPEED: f64 = 0.5 / STRING_STEP / 360.0;
// The glow is seen this far ahead of a wave at that speed, in scene heights:
// probed on captures, it peaks 0.5 s out at a third of the height, 1 s at a
// half and 1.5 s at two thirds. Without it a string rings after the glow has
// passed it.
const LEAD: f64 = 1.0 / 6.0;
// Seconds before the nearest answer, so that strings that cross or touch are
// heard one after the other instead of as one louder note.
const SOONEST: f64 = 0.12;
// Answers weaker than this are not worth sounding.
const FAINTEST: f64 = 0.05;
// An answer this long overdue, after a stalled frame, is dropped.
const LATEST: f64 = 0.25;
// Points within which two approaches count as equally near.
const TIE: f64 = 1;
// An answer is struck no nearer an end than this, where the swing would be a
// kink too small to see.
const INSET: f64 = 0.2;
// Bounds on whatever echoStrength asks for.
const MOST_GENERATIONS: i32 = 6;
const MOST_PENDING: i32 = 48;

/// How hard a string answers a ripple, 0 to 1; 0 leaves it silent. This is
/// the character of the instrument.
///
/// strength: how hard the note that sent the ripple was, 0 to 1.
/// distance: how far the ripple ran, in scene heights.
/// generation: 1 answers a note played on a string, 2 answers that answer,
///   and so on.
export function echoStrength(strength: f64, distance: f64, generation: i32): f64 {
    // TODO: yours to decide. As it stands, only notes that were played are
    // answered, at 60% of their strength, fading to half that a screen away.
    // Allowing generation 2 and beyond lets strings pass a note back and
    // forth until it fades below hearing.
    if (generation > 1) return 0;
    return strength * 0.6 * Math.max(0.5, 1 - 0.5 * distance);
}

// An answer on its way.
class Pending {
    line: StringLine;
    along: f64;
    strength: f64;
    generation: i32;
    wait: f64;

    constructor(line: StringLine, along: f64, strength: f64, generation: i32, wait: f64) {
        this.line = line;
        this.along = along;
        this.strength = strength;
        this.generation = generation;
        this.wait = wait;
    }
}

// The closest approach of one string to another: how far, and where along
// the second, 0 to 1.
class Approach {
    distance: f64 = 0;
    along: f64 = 0;
}

export class Echoes {
    private pending: Array<Pending> = [];
    private approach: Approach = new Approach();

    /// Sends a ripple out from `source`, struck with `strength`. A note
    /// played is answered every time; an answer only reaches strings with
    /// nothing already on the way, so a chain cannot pile up on itself.
    ripple(strings: Strings, source: StringLine, strength: f64, generation: i32 = 1): void {
        if (generation > MOST_GENERATIONS) return;
        let height = Math.max(strings.height, 1);
        for (let i = 0; i < strings.lines.length; i++) {
            let line = strings.lines[i];
            if (line == source || line.leaving) continue;
            if (this.pending.length >= MOST_PENDING) return;
            if (generation > 1 && this.expects(line)) continue;
            closest(source, line, this.approach);
            let distance = this.approach.distance / height;
            let answer = Math.min(echoStrength(strength, distance, generation), 1);
            if (answer < FAINTEST) continue;
            this.pending.push(new Pending(line, this.approach.along, answer, generation,
                Math.max((distance - LEAD) / RIPPLE_SPEED, SOONEST)));
        }
    }

    /// Moves the ripples on. The strings they reach ring, each adding what to
    /// sound to `notes`. A string that has faded or is under a finger stays
    /// quiet.
    advance(strings: Strings, seconds: f64, notes: Array<Struck>): void {
        let due: Array<Pending> = [];
        for (let i = this.pending.length - 1; i >= 0; i--) {
            let echo = this.pending[i];
            echo.wait -= Math.max(0, seconds);
            if (echo.wait > 0) continue;
            this.pending.splice(i, 1);
            if (echo.wait >= -LATEST) due.push(echo);
        }
        // Rung after the sweep, as each sends a ripple of its own.
        for (let i = 0; i < due.length; i++) {
            let echo = due[i];
            let line = echo.line;
            if (!strings.keeps(line) || line == strings.held) continue;
            let along = Math.min(Math.max(echo.along, INSET), 1 - INSET);
            let note = new Struck();
            note.locate(strings, line, along);
            line.nudge(along, line.length * PULL_LIMIT * echo.strength);
            note.frequency = line.frequency;
            note.strength = echo.strength;
            notes.push(note);
            this.ripple(strings, line, echo.strength, echo.generation + 1);
        }
    }

    private expects(line: StringLine): bool {
        for (let i = 0; i < this.pending.length; i++) {
            if (this.pending[i].line == line) return true;
        }
        return false;
    }
}

// Sets `into` to where on `to` comes nearest `from`.
function closest(from: StringLine, to: StringLine, into: Approach): void {
    let rx = from.bx - from.ax;
    let ry = from.by - from.ay;
    let sx = to.bx - to.ax;
    let sy = to.by - to.ay;
    let cross = rx * sy - ry * sx;
    if (cross != 0) {
        let t = ((to.ax - from.ax) * sy - (to.ay - from.ay) * sx) / cross;
        let u = ((to.ax - from.ax) * ry - (to.ay - from.ay) * rx) / cross;
        if (t >= 0 && t <= 1 && u >= 0 && u <= 1) {
            into.distance = 0;
            into.along = u;
            return;
        }
    }
    // Apart, the nearest approach is at one of the four ends. Strings lying
    // side by side tie along their overlap, and are struck in its middle.
    let alongs: StaticArray<f64> = [alongOf(from.ax, from.ay, to), alongOf(from.bx, from.by, to), 0, 1];
    let distances: StaticArray<f64> = [
        distanceTo(from.ax, from.ay, to), distanceTo(from.bx, from.by, to),
        distanceTo(to.ax, to.ay, from), distanceTo(to.bx, to.by, from),
    ];
    let nearest = Math.min(Math.min(distances[0], distances[1]), Math.min(distances[2], distances[3]));
    let sum: f64 = 0;
    let ties = 0;
    for (let i = 0; i < 4; i++) {
        if (distances[i] - nearest > TIE) continue;
        sum += alongs[i];
        ties++;
    }
    into.distance = nearest;
    into.along = sum / <f64>ties;
}

// How far along `line`, 0 to 1, it passes nearest the point.
function alongOf(x: f64, y: f64, line: StringLine): f64 {
    let dx = line.bx - line.ax;
    let dy = line.by - line.ay;
    let along = ((x - line.ax) * dx + (y - line.ay) * dy) / (line.length * line.length);
    return Math.min(Math.max(along, 0), 1);
}

function distanceTo(x: f64, y: f64, line: StringLine): f64 {
    let along = alongOf(x, y, line);
    let dx = line.ax + (line.bx - line.ax) * along - x;
    let dy = line.ay + (line.by - line.ay) * along - y;
    return Math.sqrt(dx * dx + dy * dy);
}
