// 물결현: lines drawn across a dark surface become strings. Pulled aside and
// let go, a string sounds, and its swing spreads through the surface as
// ripples and ink.
import { Pond } from "./pond";
import { Layout, Context } from "rive/host";
import { Renderer } from "rive/renderer";
import { PointerEvent } from "rive/events";
import { Audio, AudioHandle } from "rive/audio";
import { PropertyNumber, PropertyString } from "rive/data";
import { Artboard } from "rive/artboard";
import { Medium, MAX_STRINGS, STEP } from "./medium";
import { Struck, SAMPLES } from "./strings";
import { Inputs, Note, Pluck } from "./pluck";
import { Performance } from "./performance";
import { harmonyId } from "./harmony";
import { skin, skinOf, SKINS } from "./skin";
import { Dock, BUTTON_SIZE, BUTTON_PHRASE, BUTTON_SEED, BUTTON_TAP, BUTTON_SKIN, BUTTON_RAIN, NO_BUTTON } from "./dock";

// The most time one draw catches the surface up on. A frame can come late,
// and a headless capture advances many times before its single draw.
const MAX_CATCH_UP: f64 = 0.5;
// How hard a string at full swing pushes the surface each step.
const PUSH: f64 = 0.045;
// Points to either side of a string its push reaches.
const REACH: f64 = 12;
// Points a string held by a finger may move in a step and leave the water
// still: a hand easing a string aside moves it about a point a step, and
// slides it through the water. Let go, every motion stirs it.
const QUIET: f64 = 2;
// Times the sound is started before a failing one is left silent.
const MAX_SOUND_STARTS: i32 = 3;

/// True in the build made with --define=STANDALONE_UI (or `defines:` in
/// rive.yaml), which draws its own title and dock for a host with no page
/// around the scene, such as Realm. A define of 0 or false counts as off.
export function standaloneUi(): bool {
    if (isDefined(STANDALONE_UI)) {
        return <i32>STANDALONE_UI != 0;
    }
    return false;
}

export class Main extends Layout {
    // 1 draws the markers that show which way up the scene arrives and what
    // the GPU offers. Off by default; set to 1 when checking a new backend.
    @input debug: f64 = 0;
    @input lengthFraction: f64 = 0.5;
    @input pluckStrength: f64 = 0.5;
    @input pondEnabled: f64 = 0;
    // The standalone build's title and dock button. Other builds leave them
    // unused.
    @input title: Artboard? = null;
    @input dockButton: Artboard? = null;

    context: Context? = null;
    medium: Medium = new Medium();
    performance: Performance = new Performance();
    // Off unless built standalone; a test may turn it on to drive the dock
    // without a host.
    standalone: bool = standaloneUi();
    pond: Pond? = standaloneUi() ? new Pond() : null;
    dock: Dock = new Dock();
    publishedRevision: i32 = -1;
    cursorProperty: PropertyString? = null;
    cancelProperty: PropertyNumber? = null;
    harmonyProperty: PropertyNumber? = null;
    starterHarmony: i32 = 0;
    previewProperty: PropertyNumber? = null;
    drawingProperty: PropertyNumber? = null;
    letterProperty: PropertyString? = null;
    letterInProperty: PropertyString? = null;
    letterOwnerProperty: PropertyNumber? = null;
    tapModeProperty: PropertyNumber? = null;
    skinProperty: PropertyNumber? = null;
    echoCountProperty: PropertyNumber? = null;
    echoFrequencyProperty: PropertyNumber? = null;
    echoGainProperty: PropertyNumber? = null;
    echoPanProperty: PropertyNumber? = null;
    notePanProperty: PropertyNumber? = null;
    rainPanProperty: PropertyNumber? = null;
    cancelSerial: f64 = 0;
    // The received letter last handed to the performance.
    letterIn: string = "";
    publishedLetter: string = "";

    inputs: Inputs = new Inputs();
    note: Note = new Note();
    sound: AudioHandle? = null;
    soundStarts: i32 = 0;

    pending: f64 = 0;
    // Scratch for one string's shape and motion, handed to the surface
    // each step.
    offsets: StaticArray<f32> = new StaticArray<f32>(SAMPLES);
    previous: StaticArray<f32> = new StaticArray<f32>(SAMPLES);

    override init(context: Context): bool {
        this.context = context;
        if (this.standalone) this.dock.attach(this.title, this.dockButton);
        if (!this.medium.setup(context)) {
            return false;
        }
        return true;
    }

    override resize(width: f64, height: f64, scale: f64): void {
        if (this.standalone) this.performance.resizeRealm(width, height);
        else this.performance.resize(width, height);
        let pond = this.pond;
        if (pond != null) pond.resize(width, height);
        this.medium.resize(width, height, scale);
        if (this.standalone) {
            this.performance.rememberTake = true;
            this.performance.guide.lineWait = 6;
            this.dock.resize(width, height);
            this.performance.starterTop = this.dock.layout.starterTop;
            this.performance.starterBottom = this.dock.layout.starterBottom;
            this.performance.rainBottom = this.dock.layout.top - 40;
        }
    }

    // The web host can enable the pond after the first layout, without
    // switching the instrument to the Realm dock or recording a take.
    private setPond(enabled: bool): void {
        if (enabled == (this.pond != null)) return;
        let pond = enabled ? new Pond() : null;
        if (pond != null) pond.resize(this.medium.width, this.medium.height);
        this.pond = pond;
    }

    override advance(seconds: f64): bool {
        this.syncControls();
        this.setPond(this.standalone || this.pondEnabled > 0);
        let pond = this.pond;
        if (pond != null) {
            // Never start audio for an unattended page or a loaded letter.
            let duet = this.soundStarts > 0 && this.performance.koiTurn;
            pond.advance(seconds, duet ? this.performance.strings : null);
            if (pond.hit) {
                this.send(pond.frequency, pond.gain, pond.hitX, this.echoPanProperty, pond.blue);
                this.automaticNote(pond.frequency, pond.gain);
                this.medium.drop(pond.hitX, pond.hitY);
            }
        }
        let note = this.performance.advance(seconds);
        if (note != null) this.soundNote(note);
        let echoes = this.performance.echoes;
        for (let i = 0; i < echoes.length; i++) this.soundEcho(echoes[i]);
        let rain = this.performance.rain;
        if (rain.hit) {
            this.send(rain.frequency, rain.gain, rain.hitX, this.rainPanProperty);
            if (pond != null) pond.listen(rain.hitX, rain.hitY, rain.gain, false);
            this.medium.drop(rain.hitX, rain.hitY);
        }
        this.publish();
        if (this.standalone) this.advanceDock(seconds);
        this.pending = Math.min(this.pending + seconds, MAX_CATCH_UP);
        // --render-audio never calls draw. Run its string steps here so
        // the fish and rain meet the same moving wires as the video.
        if (isDefined(AUDIO_ONLY)) {
            let steps = this.takeSteps();
            for (let i = 0; i < steps; i++) this.performance.strings.step();
        }
        return true;
    }

    private syncControls(): void {
        let context = this.context;
        if (context == null) return;
        if (this.cursorProperty == null) {
            let model = context.viewModel();
            if (model == null) return;
            this.cursorProperty = model.getString("cursor");
            this.cancelProperty = model.getNumber("cancelGesture");
            this.harmonyProperty = model.getNumber("harmony");
            this.previewProperty = model.getNumber("previewFrequency");
            this.drawingProperty = model.getNumber("drawing");
            this.letterProperty = model.getString("letter");
            this.letterInProperty = model.getString("letterIn");
            this.letterOwnerProperty = model.getNumber("letterOwner");
            this.tapModeProperty = model.getNumber("tapMode");
            this.skinProperty = model.getNumber("skin");
            this.echoCountProperty = model.getNumber("echoCount");
            this.echoFrequencyProperty = model.getNumber("echoFrequency");
            this.echoGainProperty = model.getNumber("echoGain");
            this.echoPanProperty = model.getNumber("echoPan");
            this.notePanProperty = model.getNumber("notePan");
            this.rainPanProperty = model.getNumber("rainPan");
        }
        let cancel = this.cancelProperty;
        if (cancel != null && cancel.value != this.cancelSerial) {
            this.cancelSerial = cancel.value;
            this.performance.cancel();
        }
        let harmony = this.harmonyProperty;
        if (harmony != null) this.starterHarmony = harmonyId(harmony.value);
        let tapMode = this.tapModeProperty;
        if (tapMode != null) this.performance.setTapMode(tapMode.value > 0);
        let skinValue = this.skinProperty;
        if (skinValue != null) skin.set(skinOf(skinValue.value));
        let letterIn = this.letterInProperty;
        if (letterIn != null && letterIn.value != this.letterIn) {
            this.letterIn = letterIn.value;
            let owner = this.letterOwnerProperty;
            if (this.letterIn.length > 0) this.performance.loadLetter(this.letterIn, owner != null ? <i32>owner.value : -1);
        }
    }

    // Starts the sound, or starts it again after it failed. It waits for a
    // press because a browser gives a page no sound before one, and gives
    // up after a few tries so a lasting fault is not retried for ever.
    private wakeSound(): void {
        let sound = this.sound;
        if (sound != null) {
            let failed = sound.failed;
            if (failed == null) {
                return;
            }
            let context = this.context;
            if (context != null) {
                context.log("janhyang: sound stopped: " + failed);
            }
            sound.release();
            this.sound = null;
        }
        if (this.soundStarts >= MAX_SOUND_STARTS) {
            return;
        }
        this.soundStarts++;
        this.sound = Audio.start(() => new Pluck(), this.inputs);
    }

    override pointerDown(event: PointerEvent): void {
        this.syncControls();
        if (this.standalone && this.dock.press(event.id, event.position.x, event.position.y) != NO_BUTTON) {
            event.hit();
            return;
        }
        if (this.performance.press(event.id, event.position.x, event.position.y)) {
            this.wakeSound();
            let note = this.performance.tapNote;
            if (note != null) this.soundNote(note);
            event.hit();
        }
        this.publish();
    }

    override pointerMove(event: PointerEvent): void {
        this.syncControls();
        if (this.standalone) {
            // A pointer leaving the scene arrives here as a move, and after
            // every touch lift. When the gesture was the dock's, that exit
            // must not reach the strings, whose leave would stop a phrase
            // the play button just started.
            if (event.type == "pointerExit") {
                if (this.dockLeave(event.id)) {
                    event.hit();
                    return;
                }
            } else if (this.dock.move(event.id, event.position.x, event.position.y)) {
                event.hit();
                return;
            }
        }
        if (this.performance.move(event.id, event.position.x, event.position.y)) event.hit();
        // A finger has no hover: once it lifts, or the mouse leaves, the
        // string under it is no longer lit.
        if (this.standalone && event.type == "pointerExit") this.performance.unhover();
        this.publish();
    }

    override pointerUp(event: PointerEvent): void {
        // Apply pending cancellation before a release can create a string/note.
        this.syncControls();
        if (this.standalone) {
            let owned = this.dock.owns(event.id);
            let button = this.dock.release(event.id, event.position.x, event.position.y);
            if (owned) {
                event.hit();
                this.pressButton(button);
                return;
            }
        }
        let result = this.performance.release(event.id, event.position.x, event.position.y);
        if (result.accepted) {
            if (result.tapped) this.medium.drop(result.x, result.y);
            let note = result.note;
            if (note != null) this.soundNote(note);
            event.hit();
        }
        this.publish();
    }

    private soundNote(struck: Struck): void {
        let pond = this.pond;
        if (pond != null) pond.listen(struck.x, struck.y, struck.strength, false);
        this.send(struck.frequency, 0.25 + 0.75 * struck.strength, struck.x, this.notePanProperty);
    }

    // An answer has no floor under its loudness, so it stays behind the note
    // that caused it. The page is told of it too, for the sound it makes
    // itself where the file's cannot start.
    private soundEcho(struck: Struck): void {
        let pond = this.pond;
        if (pond != null) pond.listen(struck.x, struck.y, struck.strength, true);
        this.send(struck.frequency, struck.strength, struck.x, this.echoPanProperty);
        this.automaticNote(struck.frequency, struck.strength);
    }

    // The web host already has a fallback channel for automatic notes.
    private automaticNote(pitch: f64, volume: f64): void {
        let frequency = this.echoFrequencyProperty;
        let gain = this.echoGainProperty;
        let count = this.echoCountProperty;
        if (frequency == null || gain == null || count == null) return;
        frequency.value = pitch;
        gain.value = volume;
        count.value += 1;
    }

    private send(frequency: f64, gain: f64, x: f64, balance: PropertyNumber?, tail: bool = false): void {
        let width = this.medium.width;
        let pan = width > 0 ? 0.32 * Math.max(-1, Math.min(1, 2 * x / width - 1)) : 0;
        this.note.pan = <f32>pan;
        if (balance != null) balance.value = pan;
        this.note.tail = tail ? 1 : 0;
        this.note.frequency = <f32>frequency;
        this.note.gain = <f32>gain;
        this.inputs.notes.send(this.note);
    }

    @input createString(): void {
        this.syncControls();
        this.performance.createString(this.lengthFraction);
        this.publish();
    }

    @input harmonyStrings(): void {
        this.syncControls();
        this.performance.harmonyStrings(this.starterHarmony);
        this.publish();
    }

    @input playPhrase(): void {
        this.syncControls();
        if (this.performance.playPhrase()) this.wakeSound();
        this.publish();
    }

    @input toggleRain(): void {
        this.syncControls();
        if (this.performance.toggleRain(this.starterHarmony)) this.wakeSound();
        this.publish();
    }

    @input playLetter(): void {
        this.syncControls();
        if (this.performance.playLetter()) this.wakeSound();
        this.publish();
    }

    private selectString(direction: i32): void {
        this.syncControls();
        this.performance.selectString(direction);
        this.publish();
    }

    @input previousString(): void { this.selectString(-1); }
    @input nextString(): void { this.selectString(1); }

    @input pluckString(): void {
        this.syncControls();
        let note = this.performance.pluckString(this.pluckStrength);
        if (note != null) {
            this.wakeSound();
            this.soundNote(note);
        }
        this.publish();
    }

    private publish(): void {
        let performance = this.performance;
        let preview = this.previewProperty;
        let drawing = this.drawingProperty;
        let cursor = this.cursorProperty;
        if (preview != null) preview.value = performance.strings.previewFrequency;
        if (drawing != null) drawing.value = performance.strings.drawing ? 1 : 0;
        if (cursor != null && cursor.value != performance.cursor) cursor.value = performance.cursor;
        if (this.publishedRevision == performance.revision) return;
        let context = this.context;
        if (context == null) return;
        let vm = context.viewModel();
        if (vm == null) return;
        this.publishedRevision = performance.revision;
        let count = vm.getNumber("stringCount");
        let selection = vm.getNumber("selectedString");
        let frequency = vm.getNumber("frequency");
        let notes = vm.getNumber("notesPlayed");
        let demo = vm.getNumber("demoPlaying");
        if (count != null) count.value = <f64>performance.count;
        if (selection != null) selection.value = <f64>performance.selectedIndex;
        if (frequency != null) frequency.value = performance.frequency;
        if (notes != null) notes.value = <f64>performance.notesPlayed;
        if (demo != null) demo.value = performance.demoPlaying ? 1 : 0;
        let rain = performance.rain;
        let raining = vm.getNumber("rainPlaying");
        let caught = vm.getNumber("rainCaught");
        let streak = vm.getNumber("rainStreak");
        let rainFrequency = vm.getNumber("rainFrequency");
        let rainGain = vm.getNumber("rainGain");
        let rainImpacts = vm.getNumber("rainImpacts");
        if (raining != null) raining.value = rain.playing ? 1 : 0;
        if (rainFrequency != null) rainFrequency.value = rain.frequency;
        if (rainGain != null) rainGain.value = rain.gain;
        if (rainImpacts != null) rainImpacts.value = <f64>rain.impacts;
        if (caught != null) caught.value = <f64>rain.caught;
        if (streak != null) streak.value = <f64>rain.streak;
        let letter = this.letterProperty;
        if (letter != null) {
            let text = performance.letter();
            if (text != this.publishedLetter) {
                this.publishedLetter = text;
                letter.value = text;
            }
        }
    }

    // True when a leaving pointer's last gesture was the dock's. The mouse
    // may have wandered over the strings since that click, so their hover
    // still goes, but not through leave, which would stop the phrase.
    private dockLeave(id: f64): bool {
        if (!this.dock.leave(id)) return false;
        this.performance.unhover();
        this.publish();
        return true;
    }

    override pointerExit(event: PointerEvent): void {
        if (this.standalone && this.dockLeave(event.id)) return;
        this.performance.leave(event.id);
        this.publish();
    }

    private takeSteps(): i32 {
        let steps = <i32>Math.floor(this.pending / STEP);
        this.pending -= steps * STEP;
        return steps;
    }

    override draw(renderer: Renderer): void {
        let medium = this.medium;
        if (!medium.ready) {
            return;
        }
        let lines = this.performance.strings.lines;
        let steps = this.takeSteps();
        for (let i = 0; i < steps; i++) {
            // The strings and the surface move on together, a step at a time,
            // so the water answers each string where it is at that moment.
            this.performance.strings.step();
            let count = 0;
            for (let s = 0; s < lines.length && count < MAX_STRINGS; s++) {
                let line = lines[s];
                if (!line.awake) {
                    continue;
                }
                line.sample(this.offsets, this.previous);
                medium.setString(count, line.ax, line.ay, line.bx, line.by,
                    PUSH * line.presence, REACH,
                    line.heldPoint >= 0 ? QUIET : 0, line.fullSpeed, this.offsets, this.previous);
                count++;
            }
            medium.step(count);
        }
        let pond = this.pond;
        medium.show(renderer, this.debug, pond != null ? pond.time : -1);
        if (pond != null) pond.draw(renderer);
        this.performance.draw(renderer, pond != null);
        if (this.standalone) {
            this.dock.draw(renderer);
            let layout = this.dock.layout;
            if (pond != null) pond.drawTake(renderer, layout.buttonX(BUTTON_PHRASE) + BUTTON_SIZE / 2,
                layout.top + BUTTON_SIZE / 2, this.performance.takeSize, this.performance.takeIndex);
        }
    }

    // Shows each button's mode, sends the title away once there is a string,
    // and moves the buttons' own machines on.
    private advanceDock(seconds: f64): void {
        let pond = this.pond;
        if (pond != null) pond.advanceTake(seconds, this.performance.takeSize);
        let dock = this.dock;
        dock.setOn(BUTTON_PHRASE, this.performance.demoPlaying);
        dock.setOn(BUTTON_TAP, this.performance.tapMode);
        dock.setOn(BUTTON_RAIN, this.performance.rain.playing);
        dock.quiet = this.performance.count > 0;
        dock.advance(seconds);
    }

    /// Does what a dock button does when released over itself. It runs
    /// inside that release, a user gesture, so a browser lets the sound
    /// start. Tap mode and the skin go through the view model, as the web
    /// page's controls do, so they live in one place.
    pressButton(button: i32): void {
        this.syncControls();
        if (button == BUTTON_PHRASE) {
            // Play is the first button a visitor tries. On empty water the
            // phrase has nothing to play, so lay the first chord to play on.
            if (this.performance.count == 0 && !this.performance.demoPlaying) this.performance.cycleStarters();
            this.performance.playTake();
            this.wakeSound();
        } else if (button == BUTTON_SEED) {
            this.performance.cycleStarters();
            this.wakeSound();
        } else if (button == BUTTON_TAP) {
            let tapMode = this.tapModeProperty;
            if (tapMode != null) tapMode.value = this.performance.tapMode ? 0 : 1;
            else this.performance.setTapMode(!this.performance.tapMode);
        } else if (button == BUTTON_SKIN) {
            let next = (skin.id + 1) % SKINS;
            let skinValue = this.skinProperty;
            if (skinValue != null) skinValue.value = <f64>next;
            else skin.set(next);
        } else if (button == BUTTON_RAIN) {
            this.toggleRain();
            return;
        }
        this.syncControls();
        this.publish();
    }
}
