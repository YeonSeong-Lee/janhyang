import { Strings, StringLine } from "./strings";

const PATTERN: StaticArray<i32> = [0, 1, 2, 1, 0, 2, 1, 2, 0];
// Seconds between the example's notes, and after its last before it ends.
const BEAT: f64 = 0.48;
const TAIL: f64 = 0.9;

// Runs on the scene clock, so no browser timers can keep playing after pause.
// Plays either the example over the kept strings or a recorded performance.
export class Phrase {
    lines: Array<StringLine> = [];
    playing: bool = false;
    step: i32 = 0;
    wait: f64 = 0;
    // How hard the note `advance` last returned is plucked.
    strength: f64 = 0;
    // One entry per note: the line, how hard, and the seconds after it.
    private notes: Array<StringLine> = [];
    private strengths: Array<f64> = [];
    private gaps: Array<f64> = [];

    start(strings: Strings): void {
        this.lines = [];
        for (let i = 0; i < strings.lines.length; i++) {
            let line = strings.lines[i];
            if (line.leaving) continue;
            let index = 0;
            while (index < this.lines.length && this.lines[index].frequency < line.frequency) index++;
            this.lines.push(line);
            for (let j = this.lines.length - 1; j > index; j--) this.lines[j] = this.lines[j - 1];
            this.lines[index] = line;
        }
        this.clear();
        for (let i = 0; i < PATTERN.length && this.lines.length > 0; i++) {
            let index = <i32>Math.round(<f64>PATTERN[i] / 2 * <f64>(this.lines.length - 1));
            this.notes.push(this.lines[index]);
            this.strengths.push(i % 3 == 0 ? 0.48 : 0.32);
            this.gaps.push(i == PATTERN.length - 1 ? TAIL : BEAT);
        }
        this.begin();
    }

    /// Plays notes in the order given. `gaps[i]` is the seconds before note i;
    /// the first note sounds at once.
    play(notes: Array<StringLine>, strengths: Array<f64>, gaps: Array<f64>): void {
        this.lines = [];
        this.clear();
        for (let i = 0; i < notes.length; i++) {
            this.notes.push(notes[i]);
            this.strengths.push(strengths[i]);
            this.gaps.push(i + 1 < notes.length ? gaps[i + 1] : TAIL);
        }
        this.begin();
    }

    // Only the starter voices move. Keep the timing, dynamics and any
    // hand-drawn notes in their original slots, even across rapid changes.
    retune(previous: Array<StringLine>, next: Array<StringLine>): void {
        for (let i = this.step; i < this.notes.length; i++) {
            let degree = previous.indexOf(this.notes[i]);
            if (degree >= 0) this.notes[i] = next[degree];
        }
    }

    stop(): void {
        this.playing = false;
        this.lines = [];
        this.clear();
    }

    advance(seconds: f64): StringLine? {
        if (!this.playing) return null;
        this.wait -= Math.max(0, seconds);
        let due: StringLine? = null;
        while (this.wait <= 0) {
            if (this.step >= this.notes.length) {
                this.stop();
                return null;
            }
            let index = this.step++;
            // Carry elapsed time into the next interval. A late frame plays
            // only the latest due note, without stretching the phrase or
            // releasing a burst of overdue notes after a long suspension.
            this.wait += this.gaps[index];
            let line = this.notes[index];
            due = line.leaving ? null : line;
            this.strength = this.strengths[index];
        }
        return due;
    }

    private clear(): void {
        this.notes = [];
        this.strengths = [];
        this.gaps = [];
    }

    private begin(): void {
        this.step = 0;
        this.wait = 0;
        this.playing = this.notes.length > 0;
    }
}
