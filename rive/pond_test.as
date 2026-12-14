import { Stroke } from "./pond";
import { Tests } from "rive/test";
import { Performance } from "./performance";
import { Main } from "./main";
import { BUTTON_PHRASE, BUTTON_SEED } from "./dock";
import { chordMidi, frequencyOf } from "./harmony";

function scene(): Performance {
    let p = new Performance();
    p.resize(1280, 720);
    p.rememberTake = true;
    p.setTapMode(true);
    p.cycleStarters();
    return p;
}

function tap(p: Performance, degree: i32): void {
    let line = p.strings.lines[degree];
    p.press(1, 640, line.ay);
    p.release(1, 640, line.ay);
}

export class PondTests extends Tests {
    override run(): void {
        test("the web pond starts after layout without enabling Realm controls or recording", (expect) => {
            let main = new Main();
            main.standalone = false;
            main.resize(390, 844, 2);
            main.advance(0.1);
            expect.that(main.pond == null).is(true);
            main.pondEnabled = 1;
            main.advance(0.05);
            let pond = main.pond!;
            expect.that(pond.time).greaterThan(0);
            let time = pond.time;
            main.resize(844, 390, 2);
            main.advance(0.05);
            expect.that(pond.time).greaterThan(time);
            expect.that(main.performance.rememberTake).is(false);
            main.pondEnabled = 0;
            main.advance(0.05);
            expect.that(main.pond == null).is(true);
        });

        test("the pond can start before layout and Realm keeps it without a web host", (expect) => {
            let main = new Main();
            main.standalone = false;
            main.pondEnabled = 1;
            main.advance(0);
            main.resize(1280, 720, 1);
            main.advance(0.05);
            expect.that(main.pond!.time).greaterThan(0);
            let realm = new Main();
            realm.standalone = true;
            realm.resize(1280, 720, 1);
            realm.advance(0.05);
            expect.that(realm.pond!.time).greaterThan(0);
            expect.that(realm.performance.rememberTake).is(true);
        });

        test("a beat travels from shoulder to tail and a repeated note reverses the stroke", (expect) => {
            let stroke = new Stroke();
            stroke.hit(1);
            stroke.advance(1.0 / 60);
            expect.that(stroke.shoulder).greaterThan(stroke.tail);
            expect.that(stroke.tail).greaterThan(stroke.tip);
            for (let i = 0; i < 14; i++) stroke.advance(1.0 / 60);
            let before = stroke.shoulder;
            stroke.hit(1);
            expect.that(stroke.shoulder).is(before);
            for (let i = 0; i < 4; i++) stroke.advance(1.0 / 60);
            expect.that(stroke.shoulder).lessThan(-0.3);
            for (let i = 0; i < 75; i++) stroke.advance(1.0 / 60);
            expect.that(Math.abs(stroke.tip)).lessThan(0.001);
            expect.that(stroke.push).lessThan(0.001);
        });

        test("a chord strikes once at the loudest velocity and fast beats recover sooner", (expect) => {
            let chord = new Stroke();
            let loud = new Stroke();
            let soft = new Stroke();
            chord.hit(0.25);
            chord.hit(1);
            chord.hit(0.5);
            loud.hit(1);
            soft.hit(0.25);
            for (let i = 0; i < 9; i++) {
                chord.advance(1.0 / 60);
                loud.advance(1.0 / 60);
                soft.advance(1.0 / 60);
            }
            expect.that(chord.shoulder).is(loud.shoulder);
            expect.that(chord.push).greaterThan(soft.push);
            chord.hit(1);
            for (let i = 0; i < 9; i++) chord.advance(1.0 / 60);
            expect.that(chord.push).lessThan(loud.push);
        });

        test("the Realm dock plays the player's rhythm on the next chord", (expect) => {
            let main = new Main();
            main.standalone = true;
            main.resize(1280, 720, 1);
            main.pressButton(BUTTON_SEED);
            let p = main.performance;
            p.setTapMode(true);
            tap(p, 2);
            p.advance(0.375);
            tap(p, 0);
            expect.that(p.takeSize).is(2);
            main.pressButton(BUTTON_SEED);
            main.pressButton(BUTTON_PHRASE);
            expect.that(p.advance(0)!.frequency).is(frequencyOf(chordMidi(1, 2)));
            expect.that(p.takeIndex).is(0);
            expect.that(p.advance(0.25) == null).is(true);
            expect.that(p.advance(0.125)!.frequency).is(frequencyOf(chordMidi(1, 0)));
            expect.that(p.takeIndex).is(1);
            p.advance(1);
            expect.that(p.takeIndex).is(-1);
            expect.that(p.takeSize).is(2);
        });

        test("simultaneous taps roll apart and replay never records itself", (expect) => {
            let p = scene();
            tap(p, 1);
            tap(p, 2);
            let letter = p.letter();
            p.playTake();
            expect.that(p.advance(0)!.frequency).is(frequencyOf(chordMidi(0, 1)));
            expect.that(p.advance(0.07)!.frequency).is(frequencyOf(chordMidi(0, 2)));
            expect.that(p.letter()).is(letter);
            expect.that(p.playTake()).is(false);
            expect.that(p.playTake()).is(true);
            tap(p, 0);
            expect.that(p.demoPlaying).is(false);
            expect.that(p.takeSize).is(1);
        });

        test("a take rolls over at twelve and excludes echoes, rain and the example", (expect) => {
            let p = scene();
            p.playTake();
            for (let i = 0; i < 300; i++) p.advance(1.0 / 60);
            p.toggleRain(0);
            for (let i = 0; i < 180; i++) p.advance(1.0 / 60);
            p.toggleRain(0);
            expect.that(p.takeSize).is(0);
            for (let i = 0; i < 14; i++) {
                tap(p, i % 3);
                p.advance(0.2);
            }
            expect.that(p.takeSize).is(12);
            p.playTake();
            expect.that(p.advance(0)!.frequency).is(frequencyOf(chordMidi(0, 2)));
        });

        test("changing starter chords leaves a hand-drawn pitch and its timing intact", (expect) => {
            let p = scene();
            let hand = p.strings.add(200, 620, 749, 620);
            let original = hand.frequency;
            p.press(1, 271, 620);
            expect.that(Math.abs(p.tapNote!.x - 271)).lessThan(2);
            expect.that(p.tapNote!.y).is(620);
            p.release(1, 271, 620);
            p.advance(3);
            tap(p, 1);
            p.cycleStarters();
            p.cycleStarters();
            p.playTake();
            expect.that(p.advance(0)!.frequency).is(original);
            expect.that(p.advance(1.25) == null).is(true);
            expect.that(p.advance(0.25)!.frequency).is(frequencyOf(chordMidi(2, 1)));
        });

        test("the web host keeps the example after live notes", (expect) => {
            let p = scene();
            p.rememberTake = false;
            tap(p, 2);
            tap(p, 1);
            expect.that(p.takeSize).is(0);
            p.playPhrase();
            expect.that(p.advance(0)!.frequency).is(frequencyOf(chordMidi(0, 0)));
        });

        test("rotation keeps pitch, relative positions and a playing take through a zero viewport", (expect) => {
            let p = scene();
            tap(p, 0);
            p.advance(0.25);
            tap(p, 2);
            p.playTake();
            let first = p.advance(0)!;
            let line = p.strings.lines[0];
            let x = line.bx;
            let y = line.by;
            let span = line.length;
            let swing = line.swingAt(0.5);
            p.resizeRealm(0, 0);
            p.resizeRealm(390, 844);
            expect.that(line.bx).lessThan(390);
            expect.that(line.by).is(y * (844.0 / 720));
            expect.that(line.frequency).is(first.frequency);
            expect.that(p.advance(0.25)!.frequency).is(frequencyOf(chordMidi(0, 2)));
            p.resizeRealm(1280, 720);
            expect.that(Math.abs(line.bx - x)).lessThan(0.001);
            expect.that(Math.abs(line.length - span)).lessThan(0.001);
            expect.that(Math.abs(line.swingAt(0.5) - swing)).lessThan(0.001);
        });

        test("rotating in the rain preserves progress and releases a moving contact", (expect) => {
            let p = new Performance();
            p.resizeRealm(1280, 720);
            p.toggleRain(0);
            for (let i = 0; i < 100; i++) p.advance(1.0 / 60);
            let impacts = p.rain.impacts;
            expect.that(impacts).greaterThan(0);
            p.resizeRealm(390, 844);
            expect.that(p.rain.playing).is(true);
            expect.that(p.rain.hit).is(false);
            expect.that(p.rain.impacts).is(impacts);
            for (let i = 0; i < 150; i++) p.advance(1.0 / 60);
            expect.that(p.rain.impacts).greaterThan(impacts);
        });

        test("contact positions distinguish off-centre plucks from answering strings", (expect) => {
            let p = new Performance();
            p.resize(1280, 720);
            p.strings.add(200, 200, 600, 200);
            p.strings.add(200, 440, 600, 440);
            p.press(1, 300, 200);
            let note = p.release(1, 300, 260).note!;
            expect.that(Math.abs(note.x - 300)).lessThan(8);
            expect.that(note.y).greaterThan(200);
            p.advance(0.51);
            expect.that(p.echoes.length).is(1);
            expect.that(Math.abs(p.echoes[0].x - 400)).lessThan(1);
            expect.that(p.echoes[0].y).is(440);
        });
    }
}
