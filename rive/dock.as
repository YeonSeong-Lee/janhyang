// The title and button dock drawn inside the canvas for the Realm build,
// where no web page sits around the scene to hold them. The web and Toss
// builds never make one: Main only builds a Dock when STANDALONE_UI is set.
//
// The script, not the artboards, decides what a press hits. A nested
// artboard that took pointers itself would steal the release from a string
// being drawn across it, so the buttons are drawn from script-made instances
// and DockLayout says which button, if any, lies under a point.
//
// Each button instance gets its own DockButton view model, and the dock
// writes `icon`, `hover`, `down` and `on` into it. The button's own state
// machine reads them to cross-fade its look, so the art and the timing stay
// in scene.rml for the Editor. Tried first, and kept: four instances of one
// artboard, each bound with `instance(ViewModel.create("DockButton"))`, keep
// separate values (checked headless by probing each instance's colour).
import { Renderer } from "rive/renderer";
import { Artboard } from "rive/artboard";
import { Mat2D } from "rive/mat2d";
import { ViewModel, PropertyBoolean, PropertyNumber } from "rive/data";

/// The buttons, left to right. The number is also the button's `icon`.
export const BUTTON_PHRASE: i32 = 0;
export const BUTTON_SEED: i32 = 1;
export const BUTTON_TAP: i32 = 2;
export const BUTTON_SKIN: i32 = 3;
export const BUTTON_RAIN: i32 = 4;
export const BUTTONS: i32 = 5;
/// What a release did when it pressed no button.
export const NO_BUTTON: i32 = -1;

/// A button's side and the space between buttons, in points.
export const BUTTON_SIZE: f64 = 56;
export const BUTTON_GAP: f64 = 12;
// Room under the dock for a phone's home bar and rounded corners, and for
// the lip a rive.to page keeps at its bottom edge, which takes clicks.
export const BOTTOM_SAFE: f64 = 44;
// The Title artboard's size, and where its word sits from the top: lower on
// a tall phone, where the status bar and notch take the first points.
const TITLE_WIDTH: f64 = 420;
const TITLE_HEIGHT: f64 = 88;
const TITLE_TOP_WIDE: f64 = 12;
const TITLE_TOP_TALL: f64 = 40;
// Space kept between the starter strings and the title above or dock below.
const STARTER_MARGIN: f64 = 40;
// The starters never spread over more than this share of the height, so on
// a tall phone they stay a hand's reach apart.
const STARTER_SPREAD: f64 = 0.7;

// Finger ids run 0 to 255; the mouse is 0.
const POINTERS: i32 = 256;
const NOBODY: i32 = -1;
// A finger that pressed outside the dock, and so belongs to the instrument
// until it lifts.
const INSTRUMENT: i32 = -2;

/// Where the title and buttons sit for a screen size, and which button lies
/// under a point. Needs no host, so tests can measure it.
export class DockLayout {
    width: f64 = 0;
    height: f64 = 0;
    /// The dock's top-left corner.
    left: f64 = 0;
    top: f64 = 0;
    private gap: f64 = BUTTON_GAP;
    /// Where the title artboard is drawn, and at what scale.
    titleX: f64 = 0;
    titleY: f64 = 0;
    titleScale: f64 = 1;

    resize(width: f64, height: f64): void {
        this.width = width;
        this.height = height;
        this.gap = Math.max(0, Math.min(BUTTON_GAP, (width - 16 - BUTTONS * BUTTON_SIZE) / (BUTTONS - 1)));
        let span = BUTTONS * BUTTON_SIZE + (BUTTONS - 1) * this.gap;
        this.left = (width - span) / 2;
        this.top = height - BOTTOM_SAFE - BUTTON_SIZE;
        // A phone narrower than the title's artboard shrinks it to fit.
        this.titleScale = Math.min(1, width / TITLE_WIDTH);
        // Leave two full 48-point touch lanes between the three strings
        // on short landscape screens, even while the title is fading.
        if (height <= width) {
            let room = this.top - STARTER_MARGIN * 1.5 - 96 - TITLE_TOP_WIDE;
            this.titleScale = Math.min(this.titleScale, Math.max(0.5, room / TITLE_HEIGHT));
        }
        this.titleX = (width - TITLE_WIDTH * this.titleScale) / 2;
        this.titleY = height > width ? TITLE_TOP_TALL : TITLE_TOP_WIDE;
    }

    buttonX(index: i32): f64 {
        return this.left + <f64>index * (BUTTON_SIZE + this.gap);
    }

    /// The button whose square holds the point, or NO_BUTTON. The gaps
    /// between buttons belong to the water.
    hit(x: f64, y: f64): i32 {
        if (y < this.top || y >= this.top + BUTTON_SIZE) return NO_BUTTON;
        for (let i = 0; i < BUTTONS; i++) {
            let bx = this.buttonX(i);
            if (x >= bx && x < bx + BUTTON_SIZE) return i;
        }
        return NO_BUTTON;
    }

    /// The band the starter strings are laid in: under the title, above the
    /// dock.
    get starterTop(): f64 {
        return this.titleY + TITLE_HEIGHT * this.titleScale + STARTER_MARGIN / 2;
    }

    get starterBottom(): f64 {
        let top = this.starterTop;
        return Math.max(top, Math.min(this.height * STARTER_SPREAD, this.top - STARTER_MARGIN));
    }
}

// One button's instance and the view model properties the dock writes.
class ButtonView {
    artboard: Artboard;
    hover: PropertyBoolean? = null;
    down: PropertyBoolean? = null;
    on: PropertyBoolean? = null;

    constructor(artboard: Artboard, icon: i32) {
        this.artboard = artboard;
        let data = artboard.data();
        if (data == null) return;
        let number: PropertyNumber? = data.getNumber("icon");
        if (number != null) number.value = <f64>icon;
        this.hover = data.getBoolean("hover");
        this.down = data.getBoolean("down");
        this.on = data.getBoolean("on");
    }
}

function setFlag(property: PropertyBoolean?, value: bool): void {
    if (property != null && property.value != value) property.value = value;
}

function slot(id: f64): i32 {
    let index = <i32>id;
    return index >= 0 && index < POINTERS ? index : 0;
}

/// Owns the title and button instances and says which pointer belongs to
/// which button. A finger that presses a button keeps it until it lifts:
/// its moves never reach the strings, and lifting it anywhere but on that
/// button does nothing. A finger that presses the water keeps the water, so
/// a line drawn across the dock still draws.
export class Dock {
    layout: DockLayout = new DockLayout();
    // Per finger: the button it pressed, INSTRUMENT, or NOBODY.
    private owners: StaticArray<i32> = new StaticArray<i32>(POINTERS);
    // Per finger: true when its last press was on the dock, until its next
    // press. Its exit, which follows a lift on touch, is then the dock's.
    private dockGesture: StaticArray<bool> = new StaticArray<bool>(POINTERS);
    // Per button: the finger holding it, or NOBODY, and whether that finger
    // is still over it.
    private holder: StaticArray<i32> = new StaticArray<i32>(BUTTONS);
    private inside: StaticArray<bool> = new StaticArray<bool>(BUTTONS);
    private lit: StaticArray<bool> = new StaticArray<bool>(BUTTONS);
    /// The button under a pointer that holds nothing, such as a mouse at
    /// rest, or NO_BUTTON. A finger has no hover.
    hovered: i32 = NO_BUTTON;
    /// Set once there is a string: the title's intro ends early.
    quiet: bool = false;

    private views: Array<ButtonView> = [];
    private title: Artboard? = null;
    private quietProperty: PropertyBoolean? = null;

    constructor() {
        for (let i = 0; i < POINTERS; i++) this.owners[i] = NOBODY;
        for (let i = 0; i < BUTTONS; i++) this.holder[i] = NOBODY;
    }

    /// Makes the title and one instance of the button per button, once.
    /// Either artboard may be missing, and the dock then works unseen.
    attach(title: Artboard?, button: Artboard?): void {
        if (this.views.length > 0 || this.title != null) return;
        if (title != null) {
            let instance = title.instance(ViewModel.create("Title"));
            let data = instance.data();
            if (data != null) this.quietProperty = data.getBoolean("quiet");
            instance.advance(0);
            this.title = instance;
        }
        if (button != null) {
            for (let i = 0; i < BUTTONS; i++) {
                let view = new ButtonView(button.instance(ViewModel.create("DockButton")), i);
                view.artboard.advance(0);
                this.views.push(view);
            }
        }
    }

    resize(width: f64, height: f64): void {
        this.layout.resize(width, height);
    }

    /// True while this finger holds a button.
    owns(id: f64): bool {
        return this.owners[slot(id)] >= 0;
    }

    /// Hands the press to the button under it and returns that button, or
    /// gives the finger to the instrument and returns NO_BUTTON.
    press(id: f64, x: f64, y: f64): i32 {
        let finger = slot(id);
        let button = this.layout.hit(x, y);
        this.hovered = NO_BUTTON;
        if (button == NO_BUTTON) {
            this.owners[finger] = INSTRUMENT;
            this.dockGesture[finger] = false;
            return NO_BUTTON;
        }
        this.owners[finger] = button;
        this.dockGesture[finger] = true;
        // A second finger on a held button is kept off the water but does
        // nothing: the first finger's release is the one that counts.
        if (this.holder[button] == NOBODY) {
            this.holder[button] = finger;
            this.inside[button] = true;
        }
        return button;
    }

    /// True when the move belongs to a button, so the strings must not see
    /// it. A free pointer's move only updates the hover.
    move(id: f64, x: f64, y: f64): bool {
        let finger = slot(id);
        let owner = this.owners[finger];
        if (owner >= 0) {
            if (this.holder[owner] == finger) this.inside[owner] = this.layout.hit(x, y) == owner;
            return true;
        }
        this.hovered = owner == INSTRUMENT ? NO_BUTTON : this.layout.hit(x, y);
        return false;
    }

    /// Lets the finger go and returns the button to act on: the one it
    /// pressed, if it lifts over that same button, else NO_BUTTON.
    release(id: f64, x: f64, y: f64): i32 {
        let finger = slot(id);
        let owner = this.owners[finger];
        this.owners[finger] = NOBODY;
        let under = this.layout.hit(x, y);
        this.hovered = under;
        if (owner < 0 || this.holder[owner] != finger) return NO_BUTTON;
        this.holder[owner] = NOBODY;
        this.inside[owner] = false;
        return under == owner ? owner : NO_BUTTON;
    }

    /// The pointer left the scene: drop any button it held, unpressed, and
    /// its hover. True when the gesture was the dock's, so the strings
    /// should not treat the exit as theirs.
    leave(id: f64): bool {
        let finger = slot(id);
        let owner = this.owners[finger];
        this.hovered = NO_BUTTON;
        if (owner >= 0) {
            if (this.holder[owner] == finger) {
                this.holder[owner] = NOBODY;
                this.inside[owner] = false;
            }
            this.owners[finger] = NOBODY;
            return true;
        }
        return this.dockGesture[finger] && owner == NOBODY;
    }

    /// True while a finger holds the button and is still over it.
    isDown(button: i32): bool {
        return this.holder[button] != NOBODY && this.inside[button];
    }

    /// Marks a button's mode as on, such as tap mode or a phrase playing.
    setOn(button: i32, on: bool): void {
        this.lit[button] = on;
    }

    advance(seconds: f64): void {
        let title = this.title;
        if (title != null) {
            setFlag(this.quietProperty, this.quiet);
            title.advance(seconds);
        }
        for (let i = 0; i < this.views.length; i++) {
            let view = this.views[i];
            setFlag(view.hover, this.hovered == i && this.holder[i] == NOBODY);
            setFlag(view.down, this.isDown(i));
            setFlag(view.on, this.lit[i]);
            view.artboard.advance(seconds);
        }
    }

    draw(renderer: Renderer): void {
        let layout = this.layout;
        let title = this.title;
        if (title != null) {
            let scale = <f32>layout.titleScale;
            renderer.save();
            renderer.transform(Mat2D(scale, 0, 0, scale, <f32>layout.titleX, <f32>layout.titleY));
            title.draw(renderer);
            renderer.restore();
        }
        for (let i = 0; i < this.views.length; i++) {
            renderer.save();
            renderer.transform(Mat2D.withTranslation(<f32>layout.buttonX(i), <f32>layout.top));
            this.views[i].artboard.draw(renderer);
            renderer.restore();
        }
    }
}
