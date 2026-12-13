import { Tests } from "rive/test";
import { RIPPLE_SPEED } from "./echo";
import { Performance } from "./performance";
import { Struck } from "./strings";

// Two level strings 240 points apart on a 1280 by 720 scene: the ripple of
// one is seen to reach the other after half a second.
function twoStrings(): Performance {
    let performance = new Performance();
    performance.resize(1280, 720);
    performance.strings.add(200, 200, 600, 200);
    performance.strings.add(200, 440, 600, 440);
    return performance;
}

// Pulls the string under (x, y) down and lets go.
function pluck(performance: Performance, x: f64, y: f64): Struck? {
    performance.press(1, x, y);
    performance.move(1, x, y + 60);
    return performance.release(1, x, y + 60).note;
}

// Everything that answers over `seconds`, at 60 frames a second.
function listen(performance: Performance, seconds: f64): Array<Struck> {
    let heard: Array<Struck> = [];
    for (let frame = 0; frame < <i32>(seconds * 60); frame++) {
        performance.advance(1.0 / 60.0);
        for (let i = 0; i < performance.echoes.length; i++) heard.push(performance.echoes[i]);
    }
    return heard;
}

export class EchoTests extends Tests {
    override run(): void {
        test("a string answers when the ripple reaches it, and not before", (expect) => {
            expect.that(RIPPLE_SPEED * 3).is(1);
            let performance = twoStrings();
            let played = pluck(performance, 400, 200);
            expect.that(listen(performance, 0.45).length).is(0);
            let heard = listen(performance, 0.1);
            expect.that(heard.length).is(1);
            expect.that(heard[0].frequency).is(performance.strings.lines[1].frequency);
            expect.that(heard[0].strength).lessThan(played!.strength);
            expect.that(performance.strings.lines[1].awake).is(true);
        });

        test("a string lying beside is struck in its middle, not at an end", (expect) => {
            let performance = twoStrings();
            pluck(performance, 400, 200);
            listen(performance, 0.52);
            let line = performance.strings.lines[1];
            expect.that(Math.abs(line.swingAt(0.5))).greaterThan(Math.abs(line.swingAt(0.1)) * 2);
        });

        test("an answer is neither counted as played nor kept for a letter", (expect) => {
            let performance = twoStrings();
            pluck(performance, 400, 200);
            let letter = performance.letter();
            let played = performance.notesPlayed;
            expect.that(listen(performance, 2).length).is(1);
            expect.that(performance.notesPlayed).is(played);
            expect.that(performance.letter() == letter).is(true);
        });

        test("crossing strings answer at once, but after the note", (expect) => {
            let performance = twoStrings();
            performance.strings.add(300, 120, 300, 280);
            pluck(performance, 500, 200);
            expect.that(listen(performance, 0.05).length).is(0);
            expect.that(listen(performance, 0.15).length).is(1);
        });

        test("answers die out on a full surface", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            for (let i = 0; i < 12; i++) {
                let y = 100 + 40 * <f64>i;
                performance.strings.add(200, y, 600, y);
            }
            pluck(performance, 400, 100);
            expect.that(listen(performance, 3).length).greaterThan(0);
            listen(performance, 20);
            expect.that(listen(performance, 5).length).is(0);
        });

        test("a string under a finger or taken away does not answer", (expect) => {
            let held = twoStrings();
            pluck(held, 400, 200);
            held.press(2, 400, 440);
            expect.that(listen(held, 2).length).is(0);
            let gone = twoStrings();
            pluck(gone, 400, 200);
            gone.strings.lines[1].leaving = true;
            expect.that(listen(gone, 2).length).is(0);
        });

        test("an answer adds to a ringing string instead of replacing its swing", (expect) => {
            let performance = twoStrings();
            let line = performance.strings.lines[0];
            line.nudge(0.25, 20);
            let before = line.swingAt(0.25);
            line.nudge(0.75, 4);
            expect.that(line.swingAt(0.25)).greaterThan(before);
            line.nudge(0.5, 4000);
            expect.that(line.swingAt(0.5)).lessThanOrEqual(400 * 0.22);
        });
    }
}
