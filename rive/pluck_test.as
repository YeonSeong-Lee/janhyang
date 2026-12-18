import { Tests } from "rive/test";
import { Inputs, Note, Pluck } from "./pluck";

export class PluckTests extends Tests {
    override run(): void {
        test("the same pluck mirrors in stereo and downmixes to the mono voice", (expect) => {
            let left = new StaticArray<f32>(512);
            let right = new StaticArray<f32>(512);
            let mono = new StaticArray<f32>(256);
            for (let i = 0; i < 3; i++) {
                let inputs = new Inputs();
                let pluck = new Pluck();
                pluck.init(48000, 256, i == 2 ? 1 : 2, inputs);
                let note = new Note();
                note.pan = i == 0 ? -0.3 : 0.3;
                note.gain = 0.5;
                inputs.notes.send(note);
                pluck.process(i == 0 ? left : i == 1 ? right : mono, 256, 0);
            }
            let near = 0.0;
            let far = 0.0;
            for (let i = 0; i < 256; i++) {
                let l = left[i * 2];
                let r = left[i * 2 + 1];
                near += Mathf.abs(l);
                far += Mathf.abs(r);
                expect.that(l).is(right[i * 2 + 1]);
                expect.that(r).is(right[i * 2]);
                expect.that(Math.abs(0.5 * (l + r) - mono[i])).lessThan(0.000001);
            }
            expect.that(near).greaterThan(far);
        });

        test("a blue tail brush sustains longer at the same pitch", (expect) => {
            let inputs = new Inputs();
            let pluck = new Pluck();
            pluck.init(48000, 128, 1, inputs);
            let note = new Note();
            note.gain = 0.25;
            inputs.notes.send(note);
            note.tail = 1;
            inputs.notes.send(note);
            pluck.process(new StaticArray<f32>(128), 128, 0);
            expect.that(pluck.delays[1]).is(pluck.delays[0]);
            expect.that(pluck.lives[1]).greaterThan(pluck.lives[0]);
            expect.that(pluck.feedbacks[1]).greaterThan(pluck.feedbacks[0]);
        });

        test("audio preserves microtones and frequencies outside the old 55-2000 Hz limits", (expect) => {
            let inputs = new Inputs();
            let pluck = new Pluck();
            pluck.init(48000, 128, 1, inputs);
            let frequencies: StaticArray<f32> = [600.25, 600.75, 39.6, 3960.25];
            for (let i = 0; i < frequencies.length; i++) {
                let note = new Note();
                note.frequency = frequencies[i];
                note.gain = 0.5;
                inputs.notes.send(note);
            }
            let samples = new StaticArray<f32>(128);
            pluck.process(samples, 128, 0);
            for (let i = 0; i < frequencies.length; i++) {
                let actual = pluck.rate / (pluck.delays[i] + 0.5);
                expect.that(Math.abs(actual - frequencies[i])).lessThan(0.01);
            }
            let peak: f32 = 0;
            for (let i = 0; i < samples.length; i++) {
                expect.that(isFinite(samples[i])).is(true);
                peak = Mathf.max(peak, Mathf.abs(samples[i]));
            }
            expect.that(peak).greaterThan(0);
        });
    }
}
