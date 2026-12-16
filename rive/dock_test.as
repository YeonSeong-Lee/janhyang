import { Tests } from "rive/test";
import { PointerEvent } from "rive/events";
import { Vector } from "rive/vector";
import { Dock, DockLayout, BUTTON_PHRASE, BUTTON_SEED, BUTTON_TAP, BUTTON_SKIN, BUTTON_RAIN, BUTTONS, NO_BUTTON, BUTTON_SIZE, BUTTON_GAP, BOTTOM_SAFE } from "./dock";
import { Performance } from "./performance";
import { Main } from "./main";

// The centre of a button on a laid-out dock.
function centreX(layout: DockLayout, button: i32): f64 {
    return layout.buttonX(button) + BUTTON_SIZE / 2;
}

function centreY(layout: DockLayout): f64 {
    return layout.top + BUTTON_SIZE / 2;
}

// A pointer event for finger 0 at a point given in f64.
function at(x: f64, y: f64): PointerEvent {
    return new PointerEvent(0, Vector.xy(<f32>x, <f32>y));
}

export class DockTests extends Tests {
    override run(): void {
        test("the dock sits centred at the bottom, clear of a phone's home bar", (expect) => {
            let layout = new DockLayout();
            layout.resize(1280, 720);
            let span = BUTTONS * BUTTON_SIZE + (BUTTONS - 1) * BUTTON_GAP;
            expect.that(layout.left).is((1280 - span) / 2);
            expect.that(layout.top).is(720 - BOTTOM_SAFE - BUTTON_SIZE);
            layout.resize(390, 844);
            expect.that(layout.left).greaterThanOrEqual(16);
            expect.that(layout.buttonX(BUTTON_SKIN) + BUTTON_SIZE).lessThanOrEqual(390 - 16);
            expect.that(layout.top + BUTTON_SIZE).is(844 - BOTTOM_SAFE);
            // The title shrinks to fit a phone and keeps clear of its notch.
            expect.that(layout.titleScale).lessThan(1);
            expect.that(layout.titleY).greaterThan(24);
            layout.resize(320, 568);
            expect.that(layout.left).greaterThanOrEqual(8);
            expect.that(layout.buttonX(BUTTON_RAIN) + BUTTON_SIZE).lessThanOrEqual(312);
        });

        test("short landscape leaves independent touch targets for all three voices", (expect) => {
            let layout = new DockLayout();
            layout.resize(568, 320);
            expect.that(layout.starterBottom - layout.starterTop).greaterThanOrEqual(96);
            expect.that(layout.starterBottom).lessThan(layout.top - 24);
        });

        test("a point hits the button under it, and the gaps and water hit none", (expect) => {
            let layout = new DockLayout();
            layout.resize(1280, 720);
            let y = centreY(layout);
            expect.that(layout.hit(centreX(layout, BUTTON_PHRASE), y)).is(BUTTON_PHRASE);
            expect.that(layout.hit(centreX(layout, BUTTON_SEED), y)).is(BUTTON_SEED);
            expect.that(layout.hit(centreX(layout, BUTTON_TAP), y)).is(BUTTON_TAP);
            expect.that(layout.hit(centreX(layout, BUTTON_SKIN), y)).is(BUTTON_SKIN);
            expect.that(layout.hit(centreX(layout, BUTTON_RAIN), y)).is(BUTTON_RAIN);
            expect.that(layout.hit(layout.buttonX(BUTTON_SEED) - BUTTON_GAP / 2, y)).is(NO_BUTTON);
            expect.that(layout.hit(centreX(layout, BUTTON_PHRASE), layout.top - 1)).is(NO_BUTTON);
            expect.that(layout.hit(640, 360)).is(NO_BUTTON);
        });

        test("starter strings are laid between the title and the dock", (expect) => {
            let layout = new DockLayout();
            for (let size = 0; size < 2; size++) {
                if (size == 0) layout.resize(1280, 720);
                else layout.resize(390, 844);
                expect.that(layout.starterTop).greaterThan(layout.titleY + 40);
                expect.that(layout.starterBottom).greaterThan(layout.starterTop);
                expect.that(layout.starterBottom).lessThan(layout.top - 20);
            }
        });

        test("a button acts only when released over itself", (expect) => {
            let dock = new Dock();
            dock.resize(1280, 720);
            let layout = dock.layout;
            let y = centreY(layout);
            expect.that(dock.press(0, centreX(layout, BUTTON_TAP), y)).is(BUTTON_TAP);
            expect.that(dock.isDown(BUTTON_TAP)).is(true);
            expect.that(dock.move(0, 640, 300)).is(true);
            expect.that(dock.isDown(BUTTON_TAP)).is(false);
            expect.that(dock.release(0, 640, 300)).is(NO_BUTTON);
            expect.that(dock.owns(0)).is(false);
            dock.press(0, centreX(layout, BUTTON_TAP), y);
            expect.that(dock.release(0, centreX(layout, BUTTON_SKIN), y)).is(NO_BUTTON);
            dock.press(0, centreX(layout, BUTTON_TAP), y);
            expect.that(dock.release(0, centreX(layout, BUTTON_TAP) + 10, y)).is(BUTTON_TAP);
        });

        test("each finger keeps what it pressed until it lifts", (expect) => {
            let dock = new Dock();
            dock.resize(1280, 720);
            let layout = dock.layout;
            let y = centreY(layout);
            // Finger 1 draws on the water and crosses the dock: still the water's.
            expect.that(dock.press(1, 300, 400)).is(NO_BUTTON);
            expect.that(dock.move(1, centreX(layout, BUTTON_SEED), y)).is(false);
            expect.that(dock.hovered).is(NO_BUTTON);
            // Finger 2 holds play meanwhile; finger 1's lift there does nothing.
            expect.that(dock.press(2, centreX(layout, BUTTON_PHRASE), y)).is(BUTTON_PHRASE);
            expect.that(dock.owns(2)).is(true);
            expect.that(dock.owns(1)).is(false);
            expect.that(dock.release(1, centreX(layout, BUTTON_PHRASE), y)).is(NO_BUTTON);
            expect.that(dock.isDown(BUTTON_PHRASE)).is(true);
            // A third finger on the held button is kept off the water but does nothing.
            expect.that(dock.press(3, centreX(layout, BUTTON_PHRASE), y)).is(BUTTON_PHRASE);
            expect.that(dock.release(3, centreX(layout, BUTTON_PHRASE), y)).is(NO_BUTTON);
            expect.that(dock.release(2, centreX(layout, BUTTON_PHRASE), y)).is(BUTTON_PHRASE);
        });

        test("a free pointer hovers, and an exit drops hover and any press", (expect) => {
            let dock = new Dock();
            dock.resize(1280, 720);
            let layout = dock.layout;
            let y = centreY(layout);
            expect.that(dock.move(0, centreX(layout, BUTTON_SKIN), y)).is(false);
            expect.that(dock.hovered).is(BUTTON_SKIN);
            dock.press(0, centreX(layout, BUTTON_SKIN), y);
            expect.that(dock.leave(0)).is(true);
            expect.that(dock.hovered).is(NO_BUTTON);
            expect.that(dock.isDown(BUTTON_SKIN)).is(false);
            expect.that(dock.release(0, centreX(layout, BUTTON_SKIN), y)).is(NO_BUTTON);
            // The exit after a touch lift on a button is still the dock's;
            // after a lift on the water it is the strings'.
            dock.press(4, centreX(layout, BUTTON_SEED), y);
            dock.release(4, centreX(layout, BUTTON_SEED), y);
            expect.that(dock.leave(4)).is(true);
            dock.press(4, 300, 300);
            dock.release(4, 320, 300);
            expect.that(dock.leave(4)).is(false);
        });

        test("cycling starters replaces only the starters, with the next chord", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.starterTop = 140;
            performance.starterBottom = 500;
            performance.press(1, 100, 620);
            performance.move(1, 400, 620);
            performance.release(1, 400, 620);
            let drawn = performance.strings.lines[0];
            expect.that(performance.cycleStarters()).is(0);
            expect.that(performance.count).is(4);
            let firstPitch = performance.strings.lines[1].frequency;
            expect.that(performance.strings.lines[1].ay).is(140);
            expect.that(performance.strings.lines[3].ay).is(500);
            expect.that(performance.cycleStarters()).is(1);
            expect.that(performance.count).is(4);
            expect.that(performance.strings.keeps(drawn)).is(true);
            expect.that(performance.strings.lines[4].frequency).never.is(firstPitch);
            expect.that(performance.cycleStarters()).is(2);
            expect.that(performance.cycleStarters()).is(0);
            expect.that(performance.count).is(4);
        });

        test("Main sends dock presses to the buttons and other presses to the strings", (expect) => {
            let main = new Main();
            main.standalone = true;
            main.resize(1280, 720, 1);
            let layout = main.dock.layout;
            let y = centreY(layout);
            // A drag that starts on a button makes no string and fires nothing.
            main.pointerDown(at(centreX(layout, BUTTON_SEED), y));
            main.pointerMove(at(400, 300));
            main.pointerUp(at(700, 300));
            expect.that(main.performance.count).is(0);
            // A drag across the dock still makes its string.
            main.pointerDown(at(200, 668));
            main.pointerMove(at(centreX(layout, BUTTON_TAP), y));
            main.pointerUp(at(1100, 668));
            expect.that(main.performance.count).is(1);
            // A click on the chord button lays three more.
            main.pointerDown(at(centreX(layout, BUTTON_SEED), y));
            main.pointerUp(at(centreX(layout, BUTTON_SEED), y));
            expect.that(main.performance.count).is(4);
            // Tap mode toggles with no host view model to go through.
            main.pointerDown(at(centreX(layout, BUTTON_TAP), y));
            main.pointerUp(at(centreX(layout, BUTTON_TAP), y));
            expect.that(main.performance.tapMode).is(true);
        });

        test("an exit after a button click drops the strings' hover but keeps the phrase", (expect) => {
            let dock = new Dock();
            dock.resize(1280, 720);
            let layout = dock.layout;
            let y = centreY(layout);
            // A mouse that clicked a button and then pressed the water has
            // left the dock, so its exit is the strings' again.
            dock.press(0, centreX(layout, BUTTON_SEED), y);
            dock.release(0, centreX(layout, BUTTON_SEED), y);
            dock.move(0, 640, 300);
            expect.that(dock.leave(0)).is(true);
            dock.press(0, 640, 300);
            dock.release(0, 640, 300);
            expect.that(dock.leave(0)).is(false);

            let main = new Main();
            main.standalone = true;
            main.resize(1280, 720, 1);
            let mainY = centreY(main.dock.layout);
            let play = centreX(main.dock.layout, BUTTON_PHRASE);
            main.pointerDown(at(play, mainY));
            main.pointerUp(at(play, mainY));
            expect.that(main.performance.demoPlaying).is(true);
            // Over the middle starter string, then out of the scene.
            let middle = main.performance.strings.lines[1];
            main.pointerMove(at((middle.ax + middle.bx) / 2, (middle.ay + middle.by) / 2));
            expect.that(main.performance.cursor).is("grab");
            main.pointerExit(at(1279, 300));
            expect.that(main.performance.cursor).is("crosshair");
            expect.that(main.performance.strings.hovered == null).is(true);
            expect.that(main.performance.demoPlaying).is(true);
        });

        test("play on empty water lays the first chord and plays it", (expect) => {
            let main = new Main();
            main.standalone = true;
            main.resize(1280, 720, 1);
            let layout = main.dock.layout;
            let y = centreY(layout);
            main.pointerDown(at(centreX(layout, BUTTON_PHRASE), y));
            main.pointerUp(at(centreX(layout, BUTTON_PHRASE), y));
            expect.that(main.performance.count).is(3);
            expect.that(main.performance.demoPlaying).is(true);
            // A second press stops it and lays nothing new.
            main.pointerDown(at(centreX(layout, BUTTON_PHRASE), y));
            main.pointerUp(at(centreX(layout, BUTTON_PHRASE), y));
            expect.that(main.performance.demoPlaying).is(false);
            expect.that(main.performance.count).is(3);
            // The chord button then moves on to the second chord, C major.
            expect.that(main.performance.cycleStarters()).is(1);
        });

        test("without the standalone build Main gives every press to the strings", (expect) => {
            let main = new Main();
            main.standalone = false;
            main.resize(1280, 720, 1);
            let y = 720 - 24 - BUTTON_SIZE / 2;
            main.pointerDown(at(400, y));
            main.pointerMove(at(600, y));
            main.pointerUp(at(900, y));
            expect.that(main.performance.count).is(1);
        });
    }
}
