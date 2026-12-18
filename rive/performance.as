import { Renderer } from "rive/renderer";
import { Strings, StringLine, Struck, glowOf, coreOf, withAlpha, RELEASED_TAP, RELEASED_STRING, RELEASED_PLUCK } from "./strings";
import { Controls } from "./controls";
import { Guide } from "./guide";
import { Echoes } from "./echo";
import { Rain } from "./rain";
import { Phrase } from "./phrase";
import { Letter, Played, LONGEST_GAP, MAX_LETTER_NOTES, readLetter, writeLetter } from "./letter";

// How close to the edges a received string may lie: Toss's buttons above,
// the controls and the listen button below.
const LETTER_TOP: f64 = 104;
const LETTER_BOTTOM: f64 = 150;
const LETTER_SIDE: f64 = 16;
const LETTER_SHORTEST: f64 = 40;
// How hard a tap rings a string, as the buttons' moderate pluck does.
const TAP_STRENGTH: f64 = 0.5;

export class Release {
    accepted: bool = false;
    note: Struck? = null;
    tapped: bool = false;
    x: f64 = 0;
    y: f64 = 0;
}

// Owns the order of an interaction, independent of the host's GPU and audio.
// Strings and Guide also expose the visual state consumed by drawing/tests.
export class Performance {
    strings: Strings = new Strings();
    guide: Guide = new Guide();
    private controls: Controls = new Controls();
    private phrase: Phrase = new Phrase();
    private ripples: Echoes = new Echoes();
    rain: Rain = new Rain();
    /// What the strings answering a ripple sounded in the last `advance`.
    /// Answers are neither counted as notes played nor kept for a letter.
    echoes: Array<Struck> = [];
    private pointerId: f64 = -1;
    private pointerDown: bool = false;
    // A quick touch in Realm's pull mode plays on lift. Once the finger
    // travels, returning to the string can still damp it silently.
    private quickPluck: bool = false;
    private quickUntil: f64 = -1;
    private downX: f64 = 0;
    private downY: f64 = 0;

    private quickTouch(x: f64, y: f64): bool {
        let dx = x - this.downX;
        let dy = y - this.downY;
        return this.clock <= this.quickUntil && dx * dx + dy * dy <= 36;
    }
    private width: f64 = 0;
    private height: f64 = 0;
    private showSelection: bool = false;
    private releaseResult: Release = new Release();
    // While tapping, a press on a string rings it at once instead of
    // taking hold; a press on open water still draws.
    private tapping: bool = false;
    // The owner holds nothing: it tapped while no finger was down, or its
    // string was dropped when tapping began. Like the web host, the first
    // finger down keeps the hand until it lifts; until then it makes no
    // line, note or ripple and no other finger starts a pull or a line.
    private handEmpty: bool = false;
    /// The note the last press rang by tapping, or null. Borrowed until the
    /// next press.
    tapNote: Struck? = null;
    cursor: string = "crosshair";
    notesPlayed: i32 = 0;
    revision: i32 = 0;
    // Scene seconds, for the gaps between notes played by hand.
    private clock: f64 = 0;
    // A short rest after the last gesture, replay or rain belongs to the
    // player. Koi notes never reset this clock or enter either recording.
    private quiet: f64 = 0;
    get koiTurn(): bool {
        return this.quiet >= 1.8 && !this.pointerDown && !this.phrase.playing && !this.rain.playing;
    }

    private lastPlayed: f64 = -1;
    private played: Array<Played> = [];
    // Realm keeps a short take separate from the immutable letter history.
    // A chord change can then retune a take without editing a sent letter.
    rememberTake: bool = false;
    private take: Array<Played> = [];
    private freshTake: bool = false;

    get takeSize(): i32 { return this.take.length; }
    get takeIndex(): i32 {
        return this.freshTake && this.phrase.playing ? this.phrase.step - 1 : -1;
    }

    // A received letter's strings and the notes to play them back.
    private letterLines: Array<StringLine> = [];
    private letterStrengths: Array<f64> = [];
    private letterGaps: Array<f64> = [];
    private pendingLetter: Letter? = null;
    // The strings the dock's chord button laid, and the chord they play:
    // -1 before the first. Strings drawn by hand are never among them.
    private starters: Array<StringLine> = [];
    private starterChord: i32 = -1;
    // The band cycleStarters lays strings in, set by a host that draws its
    // own title and dock over the water. Below zero, seed's own band.
    starterTop: f64 = -1;
    starterBottom: f64 = -1;
    rainBottom: f64 = -1;

    get selected(): StringLine? { return this.controls.current(this.strings); }
    get count(): i32 { return this.controls.kept(this.strings).length; }
    get selectedIndex(): i32 {
        let selected = this.selected;
        let lines = this.controls.kept(this.strings);
        for (let i = 0; i < lines.length; i++) if (lines[i] == selected) return i + 1;
        return 0;
    }
    get frequency(): f64 {
        let selected = this.selected;
        return selected != null ? selected.frequency : 0;
    }
    get demoPlaying(): bool { return this.phrase.playing; }
    get tapMode(): bool { return this.tapping; }

    /// Switches between pulling strings and tapping them. A string held
    /// when tapping begins is dropped without a sound, and its finger keeps
    /// the hand, holding nothing; a line being drawn and a phrase playing
    /// carry on.
    setTapMode(on: bool): void {
        if (on == this.tapping) return;
        this.tapping = on;
        this.strings.restReach = on || this.quickPluck;
        if (on && this.strings.held != null) {
            this.strings.cancel();
            this.strings.unhover();
            this.guide.left();
            this.handEmpty = true;
        }
        this.guide.setTapMode(on);
        let hovered = this.strings.hovered;
        if (this.handEmpty) this.cursor = this.reachCursor();
        else if (!this.pointerDown) this.cursor = hovered != null ? this.reachCursor() : "crosshair";
        this.revision++;
    }

    private reachCursor(): string { return this.tapping ? "pointer" : "grab"; }

    // The web host keeps fixed page coordinates. Only a standalone
    // instrument refits its strings to the new viewport on rotation.
    resizeRealm(width: f64, height: f64): void {
        // A quick second beat lands where the string was at rest, even
        // while an echo has displaced it beyond the usual grab radius.
        this.quickPluck = true;
        this.strings.restReach = true;
        if (width <= 0 || height <= 0) return;
        if (this.width > 0 && this.height > 0 && (this.width != width || this.height != height)) {
            if (this.pointerDown) this.cancel();
            this.unhover();
            let lines = this.strings.lines;
            for (let i = 0; i < lines.length; i++) {
                lines[i].reframe(width / this.width, height / this.height);
            }
            this.rain.reframe();
            this.revision++;
        }
        this.resize(width, height);
    }

    resize(width: f64, height: f64): void {
        this.width = width;
        this.height = height;
        this.strings.height = height;
        this.guide.resize(width, height);
        let pending = this.pendingLetter;
        if (pending != null && width > 0 && height > 0) {
            this.pendingLetter = null;
            this.placeLetter(pending);
        }
    }

    advance(seconds: f64): Struck? {
        this.clock += Math.max(0, seconds);
        this.strings.advance(seconds);
        this.echoes.length = 0;
        this.ripples.advance(this.strings, seconds, this.echoes);
        if (this.rain.playing) {
            let streak = this.rain.streak;
            this.rain.advance(seconds, this.width, this.height, this.strings);
            if (this.rain.hit || this.rain.streak != streak) this.revision++;
        } else this.guide.advance(seconds, this.strings);
        if (this.pointerDown || this.phrase.playing || this.rain.playing) this.quiet = 0;
        else this.quiet += Math.min(0.12, Math.max(0, seconds));
        let wasPlaying = this.phrase.playing;
        let line = this.phrase.advance(seconds);
        if (wasPlaying && !this.phrase.playing) this.guide.left();
        let note: Struck? = null;
        if (line != null) {
            this.controls.selected = line;
            note = this.record(this.controls.pluck(this.strings, this.phrase.strength));
            this.send(line, note);
        }
        if (line != null || wasPlaying != this.phrase.playing) this.revision++;
        return note;
    }

    press(id: f64, x: f64, y: f64): bool {
        this.quiet = 0;
        this.tapNote = null;
        if (this.tapping && this.tap(x, y)) {
            if (!this.pointerDown) {
                this.pointerDown = true;
                this.pointerId = id;
                this.handEmpty = true;
            }
            return true;
        }
        if (this.pointerDown) return false;
        this.phrase.stop();
        this.showSelection = false;
        this.pointerDown = true;
        this.pointerId = id;
        this.strings.press(x, y);
        this.downX = x;
        this.downY = y;
        this.quickUntil = this.quickPluck && this.strings.held != null ? this.clock + 0.22 : -1;
        if (this.strings.held != null) this.controls.selected = this.strings.held;
        this.guide.pressed(this.strings);
        this.cursor = this.strings.held != null ? "grabbing" : "crosshair";
        this.revision++;
        return true;
    }

    move(id: f64, x: f64, y: f64): bool {
        if (this.pointerDown && id != this.pointerId) return false;
        if (this.handEmpty) return true;
        if (this.pointerDown) {
            if (!this.quickTouch(x, y)) this.quickUntil = -1;
            this.strings.drag(x, y);
            return true;
        }
        this.strings.hover(x, y);
        let hovered = this.strings.hovered;
        this.guide.hovering(hovered != null && hovered == this.guide.line);
        this.cursor = hovered != null ? this.reachCursor() : "crosshair";
        return false;
    }

    // Rings the string under a tap without taking hold of it, so other
    // fingers may tap meanwhile, and a finger already drawing carries on.
    // Like a press, it stops a phrase and sends the guide away; like a
    // pluck, it is kept for a letter.
    private tap(x: f64, y: f64): bool {
        let line = this.strings.strike(x, y, TAP_STRENGTH);
        if (line == null) return false;
        this.phrase.stop();
        this.showSelection = false;
        this.controls.selected = line;
        this.tapNote = this.record(this.strings.struck);
        this.keep(line, this.tapNote);
        this.send(line, this.tapNote);
        this.guide.tapped(this.strings);
        this.strings.unhover();
        if (!this.pointerDown) this.cursor = this.reachCursor();
        this.revision++;
        return true;
    }

    // The result is borrowed until the next release; no host state is needed.
    release(id: f64, x: f64, y: f64): Release {
        let result = this.releaseResult;
        result.accepted = false;
        result.note = null;
        result.tapped = false;
        if (!this.pointerDown || id != this.pointerId) return result;
        this.quiet = 0;
        this.pointerDown = false;
        this.pointerId = -1;
        if (this.handEmpty) {
            // Nothing was held, so there is nothing to make or sound.
            this.handEmpty = false;
            this.strings.hover(x, y);
            this.cursor = this.strings.hovered != null ? this.reachCursor() : "crosshair";
            return result;
        }
        result.accepted = true;
        let held = this.strings.held;
        result.note = this.record(this.strings.release(x, y, this.quickTouch(x, y) ? 0.32 : 0));
        this.keep(held, result.note);
        this.send(held, result.note);
        this.strings.unhover();
        this.guide.released(this.strings);
        result.tapped = this.strings.released == RELEASED_TAP;
        result.x = this.strings.tapX;
        result.y = this.strings.tapY;
        if (this.strings.released == RELEASED_STRING) {
            this.trimTake();
            this.controls.selected = this.strings.lines[this.strings.lines.length - 1];
        }
        this.strings.hover(x, y);
        this.cursor = this.strings.hovered != null ? this.reachCursor() : "crosshair";
        this.revision++;
        return result;
    }

    cancel(keepPhrase: bool = false): void {
        if (!keepPhrase) this.phrase.stop();
        this.quiet = 0;
        this.pointerDown = false;
        this.pointerId = -1;
        this.handEmpty = false;
        this.strings.cancel();
        this.strings.unhover();
        this.guide.left();
        this.cursor = "crosshair";
        this.revision++;
    }

    leave(id: f64): void {
        if (!this.pointerDown || id == this.pointerId) this.cancel();
    }

    /// Drops the hover of a pointer that left the scene with nothing in
    /// hand, and nothing else: unlike leave, a phrase keeps playing. The
    /// standalone dock uses it for an exit that follows a button click, so
    /// the string last under the mouse does not stay lit with a grab cursor.
    unhover(): void {
        if (this.pointerDown) return;
        this.strings.unhover();
        this.guide.hovering(false);
        this.cursor = "crosshair";
    }

    private beginControl(keepPhrase: bool = false): void {
        this.cancel(keepPhrase);
        this.guide.controlStarted(this.strings);
        this.showSelection = true;
    }

    createString(fraction: f64): void {
        this.beginControl();
        this.controls.create(this.strings, this.width, this.height, fraction);
        this.strings.released = RELEASED_STRING;
        this.guide.released(this.strings);
    }

    harmonyStrings(harmony: i32): void {
        this.beginControl();
        let before = this.count;
        this.controls.seed(this.strings, this.width, this.height, harmony);
        if (this.count > before) this.strings.released = RELEASED_STRING;
        this.guide.released(this.strings);
    }

    /// Lets the starter strings the last call laid fade away and lays the
    /// next chord's in their place: A minor first, then C major, F major and
    /// round again. Strings drawn by hand stay. Returns the chord laid.
    /// Unlike harmonyStrings, it lays strings even when some are there.
    cycleStarters(): i32 {
        // A live chord change keeps the transport, including a partial beat.
        this.beginControl(true);
        for (let i = 0; i < this.starters.length; i++) {
            let line = this.starters[i];
            if (this.strings.keeps(line)) line.leaving = true;
        }
        this.starterChord = (this.starterChord + 1) % 3;
        let top = this.starterTop >= 0 ? this.starterTop : 84;
        let bottom = this.starterBottom >= 0 ? this.starterBottom
            : Math.max(184, Math.min(this.height * 0.48, this.height - 340));
        let previous = this.starters;
        this.starters = this.controls.lay(this.strings, this.width, this.height, top, Math.max(top, bottom), this.starterChord);
        this.strings.released = RELEASED_STRING;
        this.guide.released(this.strings);
        for (let i = 0; i < this.take.length; i++) {
            let note = this.take[i];
            let degree = previous.indexOf(note.line);
            if (degree >= 0) note.line = this.starters[degree];
        }
        if (this.phrase.playing) {
            this.phrase.retune(previous, this.starters);
            this.guide.controlStarted(this.strings);
        }
        this.trimTake();
        this.revision++;
        return this.starterChord;
    }

    private trimTake(): void {
        for (let i = this.take.length - 1; i >= 0; i--) {
            if (!this.strings.keeps(this.take[i].line)) this.take.splice(i, 1);
        }
    }

    // Play always works on first visit. After two notes it becomes a
    // personal refrain. Playing by hand after listening starts a new take.
    playTake(): bool {
        this.trimTake();
        if (this.demoPlaying || this.take.length < 2) return this.playPhrase();
        this.rain.stop();
        this.beginControl();
        let lines: Array<StringLine> = [];
        let strengths: Array<f64> = [];
        let gaps: Array<f64> = [];
        for (let i = 0; i < this.take.length; i++) {
            let note = this.take[i];
            lines.push(note.line);
            strengths.push(note.strength);
            // Roll simultaneous taps into a quick arpeggio: Phrase returns
            // one onset per frame and would otherwise swallow chord tones.
            gaps.push(Math.max(0.065, note.gap));
        }
        this.phrase.play(lines, strengths, gaps);
        this.freshTake = true;
        return this.phrase.playing;
    }

    playPhrase(): bool {
        let wasPlaying = this.phrase.playing;
        this.rain.stop();
        this.beginControl();
        if (!wasPlaying) this.phrase.start(this.strings);
        return this.phrase.playing;
    }

    toggleRain(harmony: i32): bool {
        this.quiet = 0;
        if (this.rain.playing) {
            this.rain.stop();
        } else {
            if (this.width <= 0 || this.height <= 0) return false;
            this.beginControl();
            this.showSelection = false;
            let firstX = 0.5;
            if (this.count == 0) {
                this.controls.seedRain(this.strings, this.width, this.height, harmony, this.rainBottom);
                this.strings.released = RELEASED_STRING;
                this.guide.released(this.strings);
            } else {
                let selected = this.selected;
                if (selected != null) firstX = (selected.ax + selected.bx) / (2 * this.width);
                this.guide.left();
            }
            this.rain.start(firstX);
        }
        this.revision++;
        return this.rain.playing;
    }

    selectString(direction: i32): void {
        this.beginControl();
        this.controls.select(this.strings, direction);
        this.guide.released(this.strings);
    }

    pluckString(strength: f64): Struck? {
        this.beginControl();
        let line = this.controls.current(this.strings);
        let note = this.record(this.controls.pluck(this.strings, strength));
        this.keep(line, note);
        this.send(line, note);
        if (note != null) this.strings.released = RELEASED_PLUCK;
        this.guide.released(this.strings);
        return note;
    }

    private record(note: Struck?): Struck? {
        if (note != null) this.notesPlayed++;
        return note;
    }

    // Sends the ripple of a note out to the other strings.
    private send(line: StringLine?, note: Struck?): void {
        if (line != null && note != null) this.ripples.ripple(this.strings, line, note.strength);
    }

    // Keeps a note played by hand for the next letter. Played-back notes
    // are not kept, so a reply carries only the replier's own playing.
    private keep(line: StringLine?, note: Struck?): void {
        if (line == null || note == null) return;
        let gap = this.lastPlayed < 0 ? 0 : Math.min(this.clock - this.lastPlayed, LONGEST_GAP);
        this.lastPlayed = this.clock;
        if (this.rememberTake) {
            if (this.freshTake) this.take.length = 0;
            this.freshTake = false;
            this.trimTake();
            this.take.push(new Played(line, note.strength, gap));
            if (this.take.length > 12) this.take.shift();
        }
        this.played.push(new Played(line, note.strength, gap));
        if (this.played.length > MAX_LETTER_NOTES) this.played.shift();
    }

    /// The kept strings and the notes last played on them by hand, as a
    /// letter, or "" when there is no string.
    letter(): string {
        return writeLetter(this.controls.kept(this.strings), this.played, this.width, this.height, this.strings.owner);
    }

    /// Lays a received letter's strings on the water in place of any there,
    /// silently, each still its maker's. Strings made after it are the
    /// reader's. A faulty letter changes nothing. Before the first resize
    /// the letter waits for the scene's size.
    loadLetter(text: string, knownOwner: i32 = -1): bool {
        let letter = readLetter(text);
        if (letter == null) return false;
        this.strings.owner = letter.reader(knownOwner);
        if (this.width <= 0 || this.height <= 0) {
            this.pendingLetter = letter;
            return false;
        }
        this.placeLetter(letter);
        return true;
    }

    private placeLetter(letter: Letter): void {
        this.rain.stop();
        this.beginControl();
        this.showSelection = false;
        while (this.strings.lines.length > 0) this.strings.remove(this.strings.lines[0]);
        this.guide.line = null;
        this.played = [];
        this.take.length = 0;
        this.freshTake = false;
        this.lastPlayed = -1;
        let top = Math.min(LETTER_TOP, this.height * 0.15);
        let bottom = Math.max(top, this.height - Math.min(LETTER_BOTTOM, this.height * 0.35));
        let left = Math.min(LETTER_SIDE, this.width / 2);
        let right = Math.max(left, this.width - left);
        let added: Array<StringLine> = [];
        for (let i = 0; i < letter.lines.length; i++) {
            let source = letter.lines[i];
            let ax = Math.min(Math.max(source.x1 * this.width, left), right);
            let ay = Math.min(Math.max(source.y1 * this.height, top), bottom);
            let bx = Math.min(Math.max(source.x2 * this.width, left), right);
            let by = Math.min(Math.max(source.y2 * this.height, top), bottom);
            let length = Math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
            if (length < LETTER_SHORTEST) {
                // Squeezed by a smaller screen: widen it about its middle.
                let mx = (ax + bx) / 2;
                ax = Math.max(left, mx - LETTER_SHORTEST / 2);
                bx = Math.min(right, ax + LETTER_SHORTEST);
                ax = bx - LETTER_SHORTEST;
                ay = (ay + by) / 2;
                by = ay;
            }
            let line = this.strings.add(ax, ay, bx, by);
            // The sender's pitch, not this screen's length for it.
            line.frequency = source.frequency;
            line.owner = source.owner;
            added.push(line);
        }
        this.letterLines = [];
        this.letterStrengths = [];
        this.letterGaps = [];
        for (let i = 0; i < letter.notes.length; i++) {
            let note = letter.notes[i];
            this.letterLines.push(added[note.index]);
            this.letterStrengths.push(note.strength);
            this.letterGaps.push(note.gap);
        }
        this.controls.selected = added[added.length - 1];
        this.strings.released = RELEASED_STRING;
        this.guide.released(this.strings);
        this.revision++;
    }

    /// Plays the received notes back, or stops them. True while playing.
    playLetter(): bool {
        let wasPlaying = this.phrase.playing;
        this.rain.stop();
        this.beginControl();
        this.showSelection = false;
        if (!wasPlaying) this.phrase.play(this.letterLines, this.letterStrengths, this.letterGaps);
        return this.phrase.playing;
    }

    draw(renderer: Renderer, pond: bool): void {
        this.strings.draw(renderer);
        if (this.rain.playing) this.rain.draw(renderer, this.width, this.height, this.strings, pond);
        else this.guide.draw(renderer, this.strings);
        let selected = this.selected;
        if (this.showSelection && selected != null) {
            this.strings.drawDot(renderer, this.strings.pointOn(selected, 0.5), 4,
                withAlpha(glowOf(selected.owner), 150), coreOf(selected.owner));
        }
    }
}
