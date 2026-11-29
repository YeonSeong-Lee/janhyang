import { Tests } from "rive/test";
import { Color } from "rive/color";
import { Performance } from "./performance";
import { readLetter, MAX_LETTER_NOTES } from "./letter";
import { coreOf, MAX_KEPT } from "./strings";

function played(sender: Performance): void {
    sender.resize(1280, 720);
    sender.createString(0.3);
    sender.createString(0.75);
    sender.pluckString(0.5);
    sender.advance(0.4);
    sender.selectString(-1);
    sender.pluckString(0.85);
    sender.advance(5);
    sender.selectString(1);
    sender.pluckString(0.25);
}

export class LetterTests extends Tests {
    override run(): void {
        test("a letter carries strings, their pitch and hand-played timing", (expect) => {
            let sender = new Performance();
            played(sender);
            let text = sender.letter();
            expect.that(text.length).greaterThan(0);
            let letter = readLetter(text)!;
            expect.that(letter.lines.length).is(2);
            expect.that(letter.notes.length).is(3);
            expect.that(letter.notes[0].gap).is(0);
            expect.that(letter.notes[1].gap).is(0.4);
            // A long silence is shortened.
            expect.that(letter.notes[2].gap).is(1.5);
            expect.that(letter.notes[1].index).is(0);
            expect.that(letter.notes[1].strength).is(0.85);

            // A phone in portrait: the pitch stays the sender's.
            let receiver = new Performance();
            receiver.resize(390, 844);
            expect.that(receiver.loadLetter(text)).is(true);
            expect.that(receiver.count).is(2);
            let lines = receiver.strings.lines;
            let sent = sender.strings.lines;
            expect.that(Math.abs(lines[0].frequency - sent[0].frequency)).lessThan(0.1);
            expect.that(Math.abs(lines[1].frequency - sent[1].frequency)).lessThan(0.1);
            for (let i = 0; i < lines.length; i++) {
                expect.that(lines[i].ax).greaterThanOrEqual(16);
                expect.that(lines[i].bx).lessThanOrEqual(374);
                expect.that(lines[i].length).greaterThanOrEqual(40);
            }
            // Laying the letter down is silent and is not a note.
            expect.that(receiver.notesPlayed).is(0);
            expect.that(receiver.letter().split("~")[2]).is("");
        });

        test("playing a letter back keeps its rhythm and is not sent on", (expect) => {
            let sender = new Performance();
            played(sender);
            let receiver = new Performance();
            receiver.resize(1280, 720);
            receiver.loadLetter(sender.letter());
            expect.that(receiver.playLetter()).is(true);
            expect.that(receiver.demoPlaying).is(true);
            let first = receiver.advance(0);
            expect.that(first != null).is(true);
            expect.that(Math.abs(first!.frequency - sender.strings.lines[1].frequency)).lessThan(0.1);
            expect.that(receiver.advance(0.39) == null).is(true);
            expect.that(receiver.advance(0.02) != null).is(true);
            expect.that(receiver.advance(1.48) == null).is(true);
            expect.that(receiver.advance(0.03) != null).is(true);
            receiver.advance(1);
            expect.that(receiver.demoPlaying).is(false);
            expect.that(receiver.notesPlayed).is(3);
            expect.that(receiver.letter().split("~")[2]).is("");
            // Pressing again stops it.
            receiver.playLetter();
            expect.that(receiver.playLetter()).is(false);
            // A reply carries the replier's own notes.
            receiver.pluckString(0.5);
            expect.that(receiver.letter().split("~")[2]).is("1.50.0");
        });

        test("the example phrase is not kept as hand playing", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.harmonyStrings(0);
            performance.playPhrase();
            for (let i = 0; i < 400; i++) performance.advance(1.0 / 60);
            expect.that(performance.notesPlayed).greaterThan(0);
            expect.that(performance.letter().split("~")[2]).is("");
        });

        test("a faulty letter leaves the water as it was", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            performance.createString(0.5);
            let good = "1~100.300.900.300.2200~0.50.0";
            let twelve = "";
            for (let i = 0; i < 13; i++) twelve += (i > 0 ? "_" : "") + "100.300.900.300.2200";
            let many = "0.50.0";
            for (let i = 0; i < MAX_LETTER_NOTES; i++) many += "_0.50.10";
            let wrong: Array<string> = [
                "", "1", "1~~", "2~100.300.900.300.2200~", "1~100.300.900.300~",
                "1~100.300.900.300.2200.5~", "1~100.300.9x0.300.2200~", "1~-1.300.900.300.2200~",
                "1~100.300.1001.300.2200~", "1~100.300.900.300.199~", "1~100.300.900.300.100000~",
                "1~100.300.900.300.2200~1.50.0", "1~100.300.900.300.2200~0.9.0",
                "1~100.300.900.300.2200~0.50.151", "1~100.300.900.300.2200~0.50", "1~100.300.900.300.2200~0.50.0_",
                "1~100.300.900.300.002200~", "1~" + twelve + "~", "1~100.300.900.300.2200~" + many,
                "1~100.300.900.300.2200~0.50.0~", "1~100.300.900.300.2200_~",
                // Missing, invalid or extra ownership fields.
                "2~100.300.900.300.2200~~0", "2~100.300.900.300.2200.0~", "2~100.300.900.300.2200.0~~",
                "2~100.300.900.300.2200.16~~0", "2~100.300.900.300.2200.0~~16", "2~100.300.900.300.2200.x~~0",
                "2~100.300.900.300.2200.0~~0.0", "2~100.300.900.300.2200.0~~0.16", "2~100.300.900.300.2200.0~~0.",
                "2~100.300.900.300.2200.0~~0.1.2", "2~100.300.900.300.2200.0.0~~0", "1~100.300.900.300.2200~~0",
                "3~100.300.900.300.2200.0~~0",
            ];
            for (let i = 0; i < wrong.length; i++) {
                expect.that(readLetter(wrong[i]) == null).is(true);
                expect.that(performance.loadLetter(wrong[i])).is(false);
            }
            expect.that(performance.count).is(1);
            expect.that(readLetter(good) != null).is(true);
            expect.that(readLetter("2~100.300.900.300.2200.0~0.50.0~0") != null).is(true);
            expect.that(readLetter("2~100.300.900.300.2200.15~~14") != null).is(true);
            // Zero-length strings are widened rather than refused.
            expect.that(performance.loadLetter("1~500.500.500.500.4400~")).is(true);
            expect.that(performance.strings.lines[0].length).greaterThanOrEqual(40);
        });

        test("a string drawn and pulled by hand travels at its own pitch", (expect) => {
            let sender = new Performance();
            sender.resize(390, 844);
            sender.press(1, 60, 200);
            sender.move(1, 300, 500);
            expect.that(sender.release(1, 300, 500).accepted).is(true);
            // A short one, far above the old 4000 Hz ceiling on a tall screen.
            sender.press(2, 100, 700);
            sender.move(2, 141, 700);
            sender.release(2, 141, 700);
            expect.that(sender.count).is(2);
            let diagonal = sender.strings.lines[0];
            let short = sender.strings.lines[1];
            expect.that(short.frequency).greaterThan(4000);
            sender.advance(0.1);
            sender.press(3, 180, 350);
            sender.move(3, 164, 363);
            expect.that(sender.release(3, 164, 363).note != null).is(true);
            sender.advance(0.3);
            sender.press(4, 120.5, 700);
            sender.move(4, 120.5, 708);
            expect.that(sender.release(4, 120.5, 708).note != null).is(true);
            let text = sender.letter();
            let notes = text.split("~")[2].split("_");
            expect.that(notes.length).is(2);
            expect.that(notes[0].split(".")[0]).is("0");
            expect.that(notes[1].split(".")[0]).is("1");
            expect.that(notes[1].split(".")[2]).is("30");

            let receiver = new Performance();
            receiver.resize(390, 844);
            expect.that(receiver.loadLetter(text)).is(true);
            expect.that(Math.abs(receiver.strings.lines[0].frequency - diagonal.frequency)).lessThan(0.1);
            expect.that(Math.abs(receiver.strings.lines[1].frequency - short.frequency)).lessThan(0.1);
        });

        test("everyone's strings stay their own through a reply", (expect) => {
            let first = new Performance();
            played(first);
            expect.that(first.strings.owner).is(0);
            let sent = first.letter();
            expect.that(sent.split("~")[3]).is("0");

            let second = new Performance();
            second.resize(390, 844);
            expect.that(second.loadLetter(sent)).is(true);
            expect.that(second.strings.owner).is(1);
            second.createString(0.4);
            let lines = second.strings.lines;
            expect.that(lines.length).is(3);
            expect.that(lines[0].owner).is(0);
            expect.that(lines[1].owner).is(0);
            expect.that(lines[2].owner).is(1);
            let reply = second.letter();
            expect.that(reply.split("~")[3]).is("1");

            // Opening the reply, the first person is themselves again.
            let again = new Performance();
            again.resize(1280, 720);
            expect.that(again.loadLetter(reply, 0)).is(true);
            expect.that(again.strings.owner).is(0);
            again.createString(0.6);
            lines = again.strings.lines;
            expect.that(lines.length).is(4);
            expect.that(lines[1].owner).is(0);
            expect.that(lines[2].owner).is(1);
            expect.that(lines[3].owner).is(0);
            expect.that(again.letter().split("~")[3]).is("0");

            // And so is the second, opening that.
            let back = new Performance();
            back.resize(390, 844);
            expect.that(back.loadLetter(again.letter(), 1)).is(true);
            expect.that(back.strings.owner).is(1);

            // The very same reply, forwarded to a new player, gets a third colour.
            let third = new Performance();
            third.resize(390, 844);
            third.loadLetter(reply);
            third.press(1, 60, 750);
            third.move(1, 240, 750);
            third.release(1, 240, 750);
            expect.that(third.count).is(4);
            expect.that(third.strings.lines[3].owner).is(2);
            expect.that(readLetter(third.letter())!.lines[2].owner).is(1);
        });

        test("someone new to a surface takes a number no one on it has", (expect) => {
            let performance = new Performance();
            performance.resize(1280, 720);
            expect.that(performance.loadLetter("2~100.300.900.300.2200.0_100.400.900.400.3300.1~~1")).is(true);
            expect.that(performance.strings.owner).is(2);
            // The sender may have no string of their own.
            expect.that(performance.loadLetter("2~100.300.900.300.2200.0~~1")).is(true);
            expect.that(performance.strings.owner).is(2);
            expect.that(performance.loadLetter("2~100.300.900.300.2200.1~~1")).is(true);
            expect.that(performance.strings.owner).is(0);
            // A letter from before owners is all the first person's.
            expect.that(performance.loadLetter("1~100.300.900.300.2200~")).is(true);
            expect.that(performance.strings.owner).is(1);
            expect.that(performance.strings.lines[0].owner).is(0);
            expect.that(performance.letter().split("~")[3]).is("1");
            // Without a letter the surface is the first person's alone.
            let alone = new Performance();
            alone.resize(1280, 720);
            alone.harmonyStrings(0);
            alone.createString(0.5);
            for (let i = 0; i < alone.strings.lines.length; i++) expect.that(alone.strings.lines[i].owner).is(0);
        });

        test("a full surface still has a distinct colour for a new player", (expect) => {
            let lines: Array<string> = [];
            for (let i = 0; i < MAX_KEPT; i++) lines.push("100.300.900.300.2200." + i.toString());
            let performance = new Performance();
            performance.resize(390, 844);
            // All twelve makers have a string; the last sender only played them.
            performance.loadLetter("2~" + lines.join("_") + "~~" + MAX_KEPT.toString());
            expect.that(performance.strings.owner).is(MAX_KEPT + 1);
            let colours: Array<i32> = [];
            for (let i = 0; i <= performance.strings.owner; i++) {
                let colour = coreOf(i);
                let rgb = (Color.red(colour) << 16) | (Color.green(colour) << 8) | Color.blue(colour);
                expect.that(colours.indexOf(rgb)).is(-1);
                colours.push(rgb);
            }
        });

        test("a letter that arrives before the scene has a size waits for it", (expect) => {
            let performance = new Performance();
            expect.that(performance.loadLetter("2~100.300.900.300.2200.2~~2", 2)).is(false);
            expect.that(performance.loadLetter("bad")).is(false);
            expect.that(performance.count).is(0);
            performance.resize(390, 844);
            expect.that(performance.count).is(1);
            expect.that(performance.strings.lines[0].frequency).is(220);
            expect.that(performance.strings.owner).is(2);
        });
    }
}
