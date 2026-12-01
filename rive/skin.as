// Skins: the colours of the water and of the ink a pluck leaves in it. The
// strings keep their makers' colours under every skin, since those tell who
// drew what in a water letter, and a skin never travels in one.
//
// show.wgsl paints the water from the palette this writes, and the strings
// and the guide colour their tension with the same ink, so the two agree.
import { Buffer } from "rive/buffer";
import { Color } from "rive/color";

/// How many skins there are. web/src/skins.ts lists the same ones in the
/// same order, and any other number shows the first.
export const SKINS: i32 = 4;
// Per skin, as fractions of full: the water, the light glancing off its
// slope, then the ink from cold to hot. Every water stays dark, because the
// Toss build shows the page as its negative and the water must come out pale.
const COLOURS: i32 = 6;
const PALETTES: StaticArray<f64> = [
    // Night: deep blue, cyan, amber, near white.
    0.020, 0.028, 0.045, 0.25, 0.32, 0.45,
    0.05, 0.35, 0.95, 0.10, 0.85, 0.90, 1.00, 0.62, 0.15, 1.00, 0.95, 0.85,
    // Dusk: violet, rose, orange, peach.
    0.042, 0.022, 0.040, 0.48, 0.30, 0.40,
    0.45, 0.12, 0.70, 0.95, 0.30, 0.55, 1.00, 0.58, 0.22, 1.00, 0.90, 0.72,
    // Forest: deep teal, green, chartreuse, pale lime.
    0.014, 0.034, 0.026, 0.26, 0.42, 0.33,
    0.04, 0.40, 0.42, 0.25, 0.80, 0.45, 0.85, 0.88, 0.30, 0.96, 1.00, 0.86,
    // Moonlight: slate, periwinkle, silver, white.
    0.026, 0.027, 0.036, 0.42, 0.43, 0.52,
    0.28, 0.32, 0.62, 0.58, 0.64, 0.86, 0.86, 0.86, 0.94, 1.00, 1.00, 1.00,
];
// Where the ink's colours start in a palette.
const INK: i32 = 2;
/// Bytes the palette takes in show.wgsl's uniforms: a vec4 per colour.
export const PALETTE_BYTES: i32 = COLOURS * 16;

/// A skin number from the view model: a whole number in range, else the first.
export function skinOf(value: f64): i32 {
    if (!(value >= 0) || value >= <f64>SKINS || Math.floor(value) != value) return 0;
    return <i32>value;
}

function channel(fraction: f64): i32 {
    return <i32>Math.round(Math.min(Math.max(fraction, 0), 1) * 255);
}

export class Skin {
    id: i32 = 0;
    // The ink's four colours as the strings draw them.
    stops: StaticArray<Color> = new StaticArray<Color>(4);

    constructor() {
        this.load();
    }

    /// Shows skin `id`, or the first for a number out of range.
    set(id: i32): void {
        let next = id >= 0 && id < SKINS ? id : 0;
        if (next == this.id) return;
        this.id = next;
        this.load();
    }

    private load(): void {
        for (let i = 0; i < 4; i++) {
            let at = (this.id * COLOURS + INK + i) * 3;
            this.stops[i] = Color.rgb(channel(PALETTES[at]), channel(PALETTES[at + 1]), channel(PALETTES[at + 2]));
        }
    }

    /// The ink's colour at `amount`, from cold at 0 to hot at 1, as
    /// show.wgsl blends it.
    ink(amount: f64): Color {
        let a = Math.min(Math.max(amount, 0), 1);
        if (a < 0.33) return Color.lerp(this.stops[0], this.stops[1], <f32>(a / 0.33));
        if (a < 0.66) return Color.lerp(this.stops[1], this.stops[2], <f32>((a - 0.33) / 0.33));
        return Color.lerp(this.stops[2], this.stops[3], <f32>((a - 0.66) / 0.34));
    }

    /// Writes the palette as show.wgsl's water, glance and four ink colours.
    write(bytes: ArrayBuffer, offset: i32): void {
        for (let colour = 0; colour < COLOURS; colour++) {
            let from = (this.id * COLOURS + colour) * 3;
            let to = offset + colour * 16;
            Buffer.writef32(bytes, to, PALETTES[from]);
            Buffer.writef32(bytes, to + 4, PALETTES[from + 1]);
            Buffer.writef32(bytes, to + 8, PALETTES[from + 2]);
            Buffer.writef32(bytes, to + 12, 1);
        }
    }
}

/// The skin on show. One water is drawn at a time, so the strings, the
/// guide and the surface all read this one.
export const skin: Skin = new Skin();
