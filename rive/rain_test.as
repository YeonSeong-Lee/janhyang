import { Tests } from "rive/test";
import { Performance } from "./performance";
import { Main } from "./main";
import { BUTTON_RAIN } from "./dock";
import { compression } from "./droplet";

function surface(): Performance {
    let scene = new Performance();
    scene.resize(800, 600);
    return scene;
}

function frames(scene: Performance, count: i32): void {
    for (let i = 0; i < count; i++) {
        scene.advance(1.0 / 60.0);
        // Main.draw advances the string wave four times per 60 Hz frame.
        for (let step = 0; step < 4; step++) scene.strings.step();
    }
}

function nextHit(scene: Performance, frequency: f64 = 0): bool {
    for (let i = 0; i < 300; i++) {
        frames(scene, 1);
        if (scene.rain.hit && (frequency == 0 || scene.rain.frequency == frequency)) return true;
    }
    return false;
}

export class RainTests extends Tests {
    override run(): void {
        test("a hard landing flattens the drop more and its rebound settles", (expect) => {
            let landing = compression(0.018, 0.9);
            let rebound = compression(0.10, 0.9);
            let ripple = compression(0.18, 0.9);
            expect.that(landing).greaterThan(compression(0, 0.9));
            expect.that(landing).greaterThan(compression(0.018, 0.15));
            expect.that(landing).lessThan(1);
            expect.that(rebound).lessThan(0);
            expect.that(-rebound).lessThan(landing);
            expect.that(ripple).greaterThan(0);
            expect.that(ripple).lessThan(-rebound);
            expect.that(compression(0.45, 0.9)).is(0);
        });

        test("a falling drop rings a string drawn across the lower part of the water", (expect) => {
            let scene = new Performance();
            scene.resize(390, 720);
            scene.rain.start(0.25);
            scene.press(1, 35, 525);
            expect.that(scene.strings.drawing).is(true);
            expect.that(scene.release(1, 170, 652).accepted).is(true);
            let line = scene.selected!;
            expect.that(nextHit(scene, line.frequency)).is(true);
            expect.that(scene.rain.hitY).greaterThan(560);
            expect.that(scene.rain.caught).is(1);
            expect.that(scene.notesPlayed).is(0);
        });

        test("the first drop rings the full starter chord on a tall tablet at 30 Hz", (expect) => {
            let scene = new Performance();
            scene.resize(768, 1024);
            scene.toggleRain(1);
            let next = 0;
            for (let frame = 0; frame < 240 && next < 3; frame++) {
                scene.advance(1.0 / 30.0);
                for (let step = 0; step < 8; step++) scene.strings.step();
                if (scene.rain.hit && scene.rain.frequency == scene.strings.lines[next].frequency) next++;
            }
            expect.that(next).is(3);
            expect.that(scene.rain.caught).is(1);
        });

        test("a drop lands on the first string in its sweep and a later miss clears the streak", (expect) => {
            let scene = surface();
            let low = scene.strings.add(490, 235, 310, 235);
            let high = scene.strings.add(550, 280, 250, 160);
            scene.toggleRain(0);
            frames(scene, 73);
            expect.that(scene.rain.caught).is(0);
            // One slower frame crosses the sloped string and the one below.
            scene.advance(0.1);
            expect.that(scene.rain.hit).is(true);
            expect.that(scene.rain.frequency).is(high.frequency);
            expect.that(scene.rain.hitX).greaterThan(394);
            expect.that(scene.rain.hitY).lessThan(221);
            expect.that(high.awake).is(true);
            expect.that(low.awake).is(false);
            expect.that(scene.rain.streak).is(1);
            frames(scene, 1);
            expect.that(scene.rain.hit).is(false);
            // Once that drop has drained offscreen the next lane is empty.
            frames(scene, 360);
            expect.that(scene.rain.caught).is(1);
            expect.that(scene.rain.streak).is(0);
        });

        test("rain uses the vibrating shape and passes through a retired string", (expect) => {
            let scene = surface();
            let still = scene.strings.add(250, 250, 550, 250);
            let bent = scene.strings.add(300, 260, 500, 260);
            bent.nudge(0.5, -30);
            scene.strings.add(300, 100, 500, 100).leaving = true;
            scene.toggleRain(0);
            // Keep the bent shape fixed until the approaching drop reaches it.
            for (let i = 0; i < 85; i++) scene.advance(1.0 / 60.0);
            expect.that(scene.rain.caught).is(1);
            expect.that(scene.rain.frequency).is(bent.frequency);
            expect.that(still.awake).is(false);
            expect.that(scene.rain.hitY).lessThan(250);
        });

        test("a new string catches runoff without playing a hand note or taking a gesture", (expect) => {
            let scene = surface();
            scene.strings.add(120, 150, 280, 150);
            scene.toggleRain(0);
            expect.that(nextHit(scene)).is(true);
            expect.that(scene.rain.caught).is(1);
            scene.press(1, 110, 330);
            scene.release(1, 290, 330);
            let drawn = scene.selected!;
            let before = scene.letter();
            scene.press(2, 470, 520);
            scene.move(2, 640, 530);
            expect.that(nextHit(scene, drawn.frequency)).is(true);
            expect.that(scene.rain.caught).is(1);
            expect.that(scene.rain.impacts).greaterThan(2);
            expect.that(scene.rain.frequency).is(drawn.frequency);
            expect.that(scene.strings.drawing).is(true);
            expect.that(scene.notesPlayed).is(0);
            expect.that(scene.letter()).is(before);
            expect.that(scene.release(2, 640, 530).accepted).is(true);
        });

        test("runoff descends either slope and carries sideways speed beyond the end", (expect) => {
            for (let direction = -1; direction <= 1; direction += 2) {
                let scene = surface();
                let low = scene.strings.add(400 + 110 * direction, 366, 400 + 320 * direction, 366);
                let high = scene.strings.add(400 + 90 * direction, 225, 400 - 90 * direction, 145);
                scene.toggleRain(0);
                expect.that(nextHit(scene)).is(true);
                expect.that(scene.rain.frequency).is(high.frequency);
                let startX = scene.rain.hitX;
                frames(scene, 16);
                expect.that((scene.rain.x - startX) * direction).greaterThan(4);
                expect.that(nextHit(scene)).is(true);
                expect.that(scene.rain.frequency).is(low.frequency);
                expect.that((scene.rain.hitX - 400) * direction).greaterThan(110);
                expect.that(scene.rain.caught).is(1);
                expect.that(scene.rain.streak).is(1);
            }
        });

        test("a bead leaves a flat string in successively lower, quieter arcs before dripping through", (expect) => {
            let scene = surface();
            let lower = scene.strings.add(250, 320, 550, 320);
            let upper = scene.strings.add(200, 260, 600, 260);
            scene.toggleRain(0);
            expect.that(nextHit(scene)).is(true);
            let firstGain = scene.rain.gain;
            let previousGain = firstGain;
            let previousHeight = scene.rain.y;
            for (let hop = 0; hop < 2; hop++) {
                let start = scene.rain.y;
                let apex = start;
                for (let i = 0; i < 100; i++) {
                    frames(scene, 1);
                    apex = Math.min(apex, scene.rain.y);
                    if (scene.rain.hit) break;
                }
                let height = start - apex;
                expect.that(scene.rain.impacts).is(2 + hop);
                expect.that(scene.rain.frequency).is(upper.frequency);
                expect.that(height).greaterThan(hop == 0 ? 40 : 12);
                expect.that(height).lessThan(previousHeight * 0.65);
                expect.that(scene.rain.gain).lessThan(previousGain);
                expect.that(scene.rain.caught).is(1);
                previousHeight = height;
                previousGain = scene.rain.gain;
            }
            expect.that(nextHit(scene, lower.frequency)).is(true);
            expect.that(Math.abs(scene.rain.hitX - 400)).lessThan(8);
            expect.that(scene.rain.gain).lessThan(firstGain);
            expect.that(scene.rain.caught).is(1);
        });

        test("a bead can hit the underside of another wire on the way up and return to the first", (expect) => {
            let scene = surface();
            let floor = scene.strings.add(200, 260, 600, 260);
            scene.toggleRain(0);
            expect.that(nextHit(scene)).is(true);
            let ceiling = scene.strings.add(300, 220, 500, 220);
            expect.that(nextHit(scene)).is(true);
            expect.that(scene.rain.frequency).is(ceiling.frequency);
            expect.that(scene.rain.y).greaterThan(scene.rain.hitY);
            expect.that(nextHit(scene)).is(true);
            expect.that(scene.rain.frequency).is(floor.frequency);
            expect.that(scene.rain.impacts).is(3);
            expect.that(scene.rain.streak).is(1);
        });

        test("runoff can transfer at a junction before reaching the end", (expect) => {
            let scene = surface();
            let branch = scene.strings.add(445, 27, 445, 220);
            let upper = scene.strings.add(280, 0, 520, 72);
            scene.toggleRain(0);
            expect.that(nextHit(scene)).is(true);
            expect.that(scene.rain.frequency).is(upper.frequency);
            expect.that(nextHit(scene)).is(true);
            expect.that(scene.rain.frequency).is(branch.frequency);
            expect.that(scene.rain.hitX).is(445);
            expect.that(scene.rain.hitY).lessThan(72);
            expect.that(scene.rain.caught).is(1);
        });

        test("retiring a supporting string releases its bead where it was", (expect) => {
            let scene = surface();
            let low = scene.strings.add(275, 195, 550, 195);
            let high = scene.strings.add(300, 20, 500, 52);
            scene.toggleRain(0);
            expect.that(nextHit(scene)).is(true);
            high.leaving = true;
            expect.that(nextHit(scene)).is(true);
            expect.that(scene.rain.frequency).is(low.frequency);
            expect.that(scene.rain.caught).is(1);
        });

        test("a vertical string catches at its upper end in either drawing direction", (expect) => {
            for (let direction = 0; direction < 2; direction++) {
                let scene = surface();
                if (direction == 0) scene.strings.add(400, 400, 400, 140);
                else scene.strings.add(400, 140, 400, 400);
                scene.toggleRain(0);
                frames(scene, 80);
                expect.that(scene.rain.caught).is(1);
                expect.that(scene.rain.hitY).is(140);
            }
        });

        test("the rain button seeds an empty surface, stops cleanly and restarts on the existing strings", (expect) => {
            let main = new Main();
            main.resize(390, 844, 1);
            main.pressButton(BUTTON_RAIN);
            let scene = main.performance;
            expect.that(scene.count).is(3);
            scene.advance(60); // a sleeping tab must not play a backlog
            expect.that(scene.rain.caught).is(0);
            for (let i = 0; i < 3; i++) {
                expect.that(nextHit(scene, scene.strings.lines[i].frequency)).is(true);
                expect.that(scene.rain.frequency).is(scene.strings.lines[i].frequency);
                expect.that(scene.rain.caught).is(1);
            }
            expect.that(scene.rain.impacts).greaterThan(3);
            main.pressButton(BUTTON_RAIN);
            expect.that(scene.rain.playing).is(false);
            let score = scene.rain.caught;
            frames(scene, 180);
            expect.that(scene.rain.caught).is(score);
            main.pressButton(BUTTON_RAIN);
            expect.that(scene.rain.caught).is(0);
            expect.that(scene.count).is(3);
            scene.playPhrase();
            expect.that(scene.rain.playing).is(false);
            expect.that(scene.demoPlaying).is(true);
        });
    }
}
