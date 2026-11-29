// A letter carries a surface from one visitor to another: the strings kept
// on it and the notes last played by hand. It travels in a link, so it is
// plain text of digits and the separators `~`, `_` and `.`:
//
//   2~x1.y1.x2.y2.pitch.owner_…~string.strength.gap_…~writer
//
// Positions are thousandths of the scene's width and height, pitch is tenths
// of a hertz, strength is percent and gap is hundredths of a second before
// the note. Anyone can write a link, so every field is checked and a letter
// with any fault is refused whole.
//
// Each person on a surface has a number, and a string keeps its owner's, so
// everyone's strings are drawn in their own colour. `writer` is the sender's
// number. The host can recognise a returning player's number. A new player
// takes the first number that neither a string nor the sender is using.
//
// Letters written before owners, `1~x1.y1.x2.y2.pitch_…~string.strength.gap_…`,
// are still read: all their strings are the first person's.
import { StringLine, MAX_KEPT, OWNERS } from "./strings";

export const MAX_LETTER_NOTES: i32 = 32;
// The longest silence a letter keeps between notes, in seconds.
export const LONGEST_GAP: f64 = 1.5;
const VERSION: string = "2";
const OWNERLESS: string = "1";
const MAX_TEXT: i32 = 1200;
// The widest range five digits hold: a short string on a tall screen sounds
// far above any instrument, and the letter keeps it as it was.
const LOWEST_PITCH: i32 = 200;
const HIGHEST_PITCH: i32 = 99999;

export class LetterLine {
    x1: f64 = 0;
    y1: f64 = 0;
    x2: f64 = 0;
    y2: f64 = 0;
    frequency: f64 = 0;
    owner: i32 = 0;
}

export class LetterNote {
    index: i32 = 0;
    strength: f64 = 0;
    gap: f64 = 0;
}

export class Letter {
    lines: Array<LetterLine> = [];
    notes: Array<LetterNote> = [];
    writer: i32 = 0;

    reader(knownOwner: i32): i32 {
        if (knownOwner >= 0 && knownOwner < OWNERS) return knownOwner;
        for (let owner = 0; owner < OWNERS; owner++) {
            let free = owner != this.writer;
            for (let i = 0; free && i < this.lines.length; i++) free = this.lines[i].owner != owner;
            if (free) return owner;
        }
        // Unreachable: a letter names fewer people than there are numbers.
        return 0;
    }
}

/// A note played by hand, kept to send.
export class Played {
    line: StringLine;
    strength: f64;
    gap: f64;

    constructor(line: StringLine, strength: f64, gap: f64) {
        this.line = line;
        this.strength = strength;
        this.gap = gap;
    }
}

function whole(value: f64, low: f64, high: f64): string {
    return (<i32>Math.round(Math.min(Math.max(value, low), high))).toString();
}

/// Writes the kept strings and the notes played on them by hand.
/// Notes on retired strings are left out. Empty when there is no string.
export function writeLetter(lines: Array<StringLine>, played: Array<Played>, width: f64, height: f64,
    writer: i32): string {
    if (lines.length == 0 || width <= 0 || height <= 0) return "";
    let parts: Array<string> = [];
    for (let i = 0; i < lines.length && i < MAX_KEPT; i++) {
        let line = lines[i];
        parts.push(whole(line.ax / width * 1000, 0, 1000) + "." + whole(line.ay / height * 1000, 0, 1000) + "." +
            whole(line.bx / width * 1000, 0, 1000) + "." + whole(line.by / height * 1000, 0, 1000) + "." +
            whole(line.frequency * 10, LOWEST_PITCH, HIGHEST_PITCH) + "." + line.owner.toString());
    }
    let notes: Array<string> = [];
    for (let i = 0; i < played.length; i++) {
        let note = played[i];
        let index = -1;
        for (let j = 0; j < lines.length && j < MAX_KEPT; j++) if (lines[j] == note.line) index = j;
        if (index < 0) continue;
        let gap = notes.length == 0 ? 0 : note.gap * 100;
        notes.push(index.toString() + "." + whole(note.strength * 100, 10, 100) + "." + whole(gap, 0, LONGEST_GAP * 100));
    }
    return VERSION + "~" + parts.join("_") + "~" + notes.join("_") + "~" + writer.toString();
}

// A whole number of at most five digits within [low, high], or -1.
function field(text: string, low: i32, high: i32): i32 {
    if (text.length == 0 || text.length > 5) return -1;
    for (let i = 0; i < text.length; i++) {
        let code = text.charCodeAt(i);
        if (code < 48 || code > 57) return -1;
    }
    let value = I32.parseInt(text);
    return value < low || value > high ? -1 : value;
}

/// Reads a letter, or null when any part of it is wrong.
export function readLetter(text: string): Letter? {
    if (text.length == 0 || text.length > MAX_TEXT) return null;
    let parts = text.split("~");
    let owned = parts[0] == VERSION;
    if (!owned && parts[0] != OWNERLESS) return null;
    if (parts.length != (owned ? 4 : 3) || parts[1].length == 0) return null;
    let letter = new Letter();
    if (owned) {
        letter.writer = field(parts[3], 0, OWNERS - 1);
        if (letter.writer < 0) return null;
    }
    let lines = parts[1].split("_");
    if (lines.length > MAX_KEPT) return null;
    for (let i = 0; i < lines.length; i++) {
        let fields = lines[i].split(".");
        if (fields.length != (owned ? 6 : 5)) return null;
        let x1 = field(fields[0], 0, 1000);
        let y1 = field(fields[1], 0, 1000);
        let x2 = field(fields[2], 0, 1000);
        let y2 = field(fields[3], 0, 1000);
        let pitch = field(fields[4], LOWEST_PITCH, HIGHEST_PITCH);
        let owner = owned ? field(fields[5], 0, OWNERS - 1) : 0;
        if (x1 < 0 || y1 < 0 || x2 < 0 || y2 < 0 || pitch < 0 || owner < 0) return null;
        let line = new LetterLine();
        line.owner = owner;
        line.x1 = <f64>x1 / 1000;
        line.y1 = <f64>y1 / 1000;
        line.x2 = <f64>x2 / 1000;
        line.y2 = <f64>y2 / 1000;
        line.frequency = <f64>pitch / 10;
        letter.lines.push(line);
    }
    if (parts[2].length == 0) return letter;
    let notes = parts[2].split("_");
    if (notes.length > MAX_LETTER_NOTES) return null;
    for (let i = 0; i < notes.length; i++) {
        let fields = notes[i].split(".");
        if (fields.length != 3) return null;
        let index = field(fields[0], 0, letter.lines.length - 1);
        let strength = field(fields[1], 10, 100);
        let gap = field(fields[2], 0, <i32>(LONGEST_GAP * 100));
        if (index < 0 || strength < 0 || gap < 0) return null;
        let note = new LetterNote();
        note.index = index;
        note.strength = <f64>strength / 100;
        note.gap = i == 0 ? 0 : <f64>gap / 100;
        letter.notes.push(note);
    }
    return letter;
}
