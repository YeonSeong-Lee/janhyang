import { Tests } from "rive/test";
import { Performance } from "./performance";
import { readLetter } from "./letter";

export class PerformanceTests extends Tests {
    override run(): void {
        test("only the owner can commit a continuous-pitch stroke", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            expect.that(performance.press(1, 40, 100)).is(true);
            expect.that(performance.press(2, 50, 200)).is(false);
            performance.move(1, 399, 100);
            let preview = performance.strings.previewFrequency;
            expect.that(performance.release(2, 400, 200).accepted).is(false);
            expect.that(performance.strings.drawing).is(true);
            expect.that(performance.release(1, 399, 100).accepted).is(true);
            expect.that(performance.count).is(1);
            expect.that(performance.selectedIndex).is(1);
            expect.that(performance.frequency).is(preview);
            expect.that(preview).greaterThan(440);
            expect.that(performance.notesPlayed).is(0);
        });

        test("cancellation prevents a late release from creating or sounding a string", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.press(1, 100, 100);
            performance.move(1, 500, 100);
            performance.cancel();
            expect.that(performance.release(1, 500, 100).accepted).is(false);
            expect.that(performance.count).is(0);
            performance.createString(0.5);
            let line = performance.strings.lines[0];
            performance.press(2, (line.ax + line.bx) / 2, line.ay);
            performance.move(2, (line.ax + line.bx) / 2, line.ay + 50);
            performance.cancel();
            expect.that(performance.release(2, line.ax, line.ay).note == null).is(true);
            expect.that(performance.notesPlayed).is(0);
            expect.that(line.heldPoint).is(-1);
        });

        test("a tap reports water feedback without creating a note or string", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.press(1, 120, 180);
            let result = performance.release(1, 125, 180);
            expect.that(result.tapped).is(true);
            expect.that(result.x).is(120);
            expect.that(result.y).is(180);
            expect.that(result.note == null).is(true);
            expect.that(performance.count).is(0);
            expect.that(performance.notesPlayed).is(0);
        });

        test("buttons take over a draft and phrase playback without a late commit", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.press(1, 40, 100);
            performance.move(1, 200, 100);
            performance.harmonyStrings(0);
            expect.that(performance.release(1, 200, 100).accepted).is(false);
            expect.that(performance.count).is(3);
            expect.that(performance.playPhrase()).is(true);
            expect.that(performance.advance(0) != null).is(true);
            expect.that(performance.notesPlayed).is(1);
            performance.selectString(1);
            expect.that(performance.demoPlaying).is(false);
            expect.that(performance.advance(1) == null).is(true);
            expect.that(performance.pluckString(0.5) != null).is(true);
            expect.that(performance.notesPlayed).is(2);
        });

        test("phrase toggling and delayed completion use the production interaction path", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(1);
            expect.that(performance.playPhrase()).is(true);
            expect.that(performance.playPhrase()).is(false);
            expect.that(performance.advance(1) == null).is(true);
            performance.playPhrase();
            expect.that(performance.advance(0) != null).is(true);
            expect.that(performance.advance(60) == null).is(true);
            expect.that(performance.demoPlaying).is(false);
            expect.that(performance.notesPlayed).is(1);
        });

        test("a tap rings a string at once without taking hold of it", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            let top = performance.strings.lines[0];
            let middle = performance.strings.lines[1];
            performance.setTapMode(true);
            expect.that(performance.press(1, 640, top.ay)).is(true);
            let note = performance.tapNote;
            expect.that(note != null).is(true);
            expect.that(note!.frequency).is(top.frequency);
            expect.that(note!.strength).is(0.5);
            expect.that(performance.notesPlayed).is(1);
            expect.that(performance.selectedIndex).is(1);
            expect.that(performance.strings.held == null).is(true);
            expect.that(performance.strings.drawing).is(false);
            expect.that(top.heldPoint).is(-1);
            expect.that(top.awake).is(true);
            expect.that(performance.cursor).is("pointer");
            // A second finger rings another string before the first comes up.
            expect.that(performance.press(2, 640, middle.ay)).is(true);
            expect.that(performance.notesPlayed).is(2);
            expect.that(performance.selectedIndex).is(2);
            // Dragging the tapping finger away and lifting it makes nothing.
            performance.move(1, 640, top.ay + 300);
            expect.that(performance.release(1, 640, top.ay + 300).accepted).is(false);
            expect.that(performance.release(2, 640, middle.ay).accepted).is(false);
            expect.that(performance.count).is(3);
            expect.that(performance.notesPlayed).is(2);
        });

        test("a string just tapped can be tapped again on its line while it swings", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            performance.setTapMode(true);
            let top = performance.strings.lines[0];
            performance.press(1, 640, top.ay);
            performance.release(1, 640, top.ay);
            // On the move, and caught well away from where it rests.
            for (let i = 0; i < 240 && (i < 10 || Math.abs(top.swingAt(0.5)) < 30); i++) performance.strings.step();
            expect.that(Math.abs(top.swingAt(0.5))).greaterThan(30);
            performance.move(1, 640, top.ay);
            expect.that(performance.cursor).is("pointer");
            expect.that(performance.press(1, 640, top.ay)).is(true);
            expect.that(performance.tapNote != null).is(true);
            expect.that(performance.notesPlayed).is(2);
            expect.that(performance.strings.drawing).is(false);
        });

        test("a finger that tapped keeps the hand until it lifts, as the host's first finger does", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            let top = performance.strings.lines[0];
            let middle = performance.strings.lines[1];
            performance.setTapMode(true);
            expect.that(performance.press(1, 640, top.ay)).is(true);
            // Other fingers still ring strings, but none starts a line.
            expect.that(performance.press(2, 640, middle.ay)).is(true);
            expect.that(performance.notesPlayed).is(2);
            expect.that(performance.press(3, 100, 600)).is(false);
            expect.that(performance.strings.drawing).is(false);
            // The tapping finger itself draws nothing, and lifting it makes nothing.
            expect.that(performance.move(1, 100, 650)).is(true);
            expect.that(performance.strings.drawing).is(false);
            let result = performance.release(1, 100, 650);
            expect.that(result.accepted).is(false);
            expect.that(result.tapped).is(false);
            expect.that(result.note == null).is(true);
            expect.that(performance.count).is(3);
            expect.that(performance.notesPlayed).is(2);
            // Once it is up, the next finger down on open water draws.
            expect.that(performance.press(3, 100, 600)).is(true);
            expect.that(performance.strings.drawing).is(true);
        });

        test("turning tapping off leaves a resting tap finger holding nothing", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            let top = performance.strings.lines[0];
            let middle = performance.strings.lines[1];
            performance.setTapMode(true);
            performance.press(1, 640, top.ay);
            performance.setTapMode(false);
            expect.that(performance.press(2, 640, middle.ay)).is(false);
            expect.that(performance.strings.held == null).is(true);
            performance.move(1, 640, middle.ay + 40);
            expect.that(performance.strings.held == null).is(true);
            expect.that(performance.strings.drawing).is(false);
            expect.that(performance.release(1, 640, middle.ay + 40).accepted).is(false);
            expect.that(performance.notesPlayed).is(1);
            expect.that(performance.press(2, 640, middle.ay)).is(true);
            expect.that(performance.strings.held == middle).is(true);
        });

        test("tapping still draws on open water and leaves another finger's line alone", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            performance.setTapMode(true);
            let top = performance.strings.lines[0];
            expect.that(performance.press(1, 100, 600)).is(true);
            expect.that(performance.tapNote == null).is(true);
            performance.move(1, 400, 600);
            expect.that(performance.press(2, 640, top.ay)).is(true);
            expect.that(performance.tapNote != null).is(true);
            expect.that(performance.strings.drawing).is(true);
            expect.that(performance.release(1, 400, 600).accepted).is(true);
            expect.that(performance.count).is(4);
            expect.that(performance.selectedIndex).is(4);
            expect.that(performance.notesPlayed).is(1);
            performance.press(3, 100, 680);
            let result = performance.release(3, 102, 680);
            expect.that(result.tapped).is(true);
            expect.that(result.note == null).is(true);
            expect.that(performance.notesPlayed).is(1);
        });

        test("tapping drops a held string silently, and pulling returns when it ends", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            let top = performance.strings.lines[0];
            let middle = performance.strings.lines[1];
            performance.press(1, 640, top.ay);
            expect.that(performance.cursor).is("grabbing");
            performance.move(1, 640, top.ay + 40);
            performance.setTapMode(true);
            expect.that(performance.tapMode).is(true);
            expect.that(performance.strings.held == null).is(true);
            expect.that(top.heldPoint).is(-1);
            // The finger keeps the hand, holding nothing, until it lifts.
            expect.that(performance.cursor).is("pointer");
            expect.that(performance.press(2, 100, 600)).is(false);
            expect.that(performance.release(1, 640, top.ay + 40).accepted).is(false);
            expect.that(performance.notesPlayed).is(0);
            performance.move(1, 640, middle.ay);
            expect.that(performance.cursor).is("pointer");
            performance.setTapMode(false);
            expect.that(performance.cursor).is("grab");
            expect.that(performance.press(1, 640, middle.ay)).is(true);
            expect.that(performance.tapNote == null).is(true);
            expect.that(performance.strings.held == middle).is(true);
            expect.that(performance.notesPlayed).is(0);
        });

        test("tapped notes go into a letter as notes played by hand", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            performance.setTapMode(true);
            let lines = performance.strings.lines;
            performance.press(1, 640, lines[0].ay);
            performance.release(1, 640, lines[0].ay);
            performance.advance(0.5);
            performance.press(1, 640, lines[2].ay);
            let letter = readLetter(performance.letter());
            expect.that(letter != null).is(true);
            expect.that(letter!.notes.length).is(2);
            expect.that(letter!.notes[0].index).is(0);
            expect.that(letter!.notes[1].index).is(2);
            expect.that(letter!.notes[1].gap).greaterThan(0);
        });
    }
}
