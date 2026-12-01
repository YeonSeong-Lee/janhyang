import { Tests } from "rive/test";
import { Buffer } from "rive/buffer";
import { Color } from "rive/color";
import { PALETTE_BYTES, SKINS, Skin, skinOf } from "./skin";

function rgb(color: Color): i32 {
    return (<i32>Color.red(color) << 16) | (<i32>Color.green(color) << 8) | <i32>Color.blue(color);
}

export class SkinTests extends Tests {
    override run(): void {
        test("the first skin keeps the ink the water always had", (expect) => {
            let skin = new Skin();
            expect.that(skin.id).is(0);
            expect.that(rgb(skin.ink(0))).is(rgb(Color.rgb(13, 89, 242)));
            expect.that(rgb(skin.ink(0.33))).is(rgb(Color.rgb(26, 217, 230)));
            expect.that(rgb(skin.ink(0.66))).is(rgb(Color.rgb(255, 158, 38)));
            expect.that(rgb(skin.ink(1))).is(rgb(Color.rgb(255, 242, 217)));
            let bytes = Buffer.create(<u32>PALETTE_BYTES);
            skin.write(bytes, 0);
            expect.that(Math.abs(Buffer.readf32(bytes, 0) - 0.020)).lessThan(1e-6);
            expect.that(Math.abs(Buffer.readf32(bytes, 8) - 0.045)).lessThan(1e-6);
            expect.that(Math.abs(Buffer.readf32(bytes, 16) - 0.25)).lessThan(1e-6);
            expect.that(Math.abs(Buffer.readf32(bytes, 32) - 0.05)).lessThan(1e-6);
            expect.that(Math.abs(Buffer.readf32(bytes, 80 + 8) - 0.85)).lessThan(1e-6);
        });

        test("only a whole skin number in range is shown; anything else shows the first", (expect) => {
            expect.that(skinOf(0)).is(0);
            expect.that(skinOf(<f64>(SKINS - 1))).is(SKINS - 1);
            expect.that(skinOf(<f64>SKINS)).is(0);
            expect.that(skinOf(-1)).is(0);
            expect.that(skinOf(1.5)).is(0);
            expect.that(skinOf(NaN)).is(0);
            let skin = new Skin();
            skin.set(SKINS);
            expect.that(skin.id).is(0);
            skin.set(-3);
            expect.that(skin.id).is(0);
        });

        test("each skin has its own water and ink, and switching back restores the first", (expect) => {
            let skin = new Skin();
            let first = rgb(skin.ink(0.5));
            let seen = new Set<i32>();
            let waters = new Set<f64>();
            let bytes = Buffer.create(<u32>PALETTE_BYTES);
            for (let id = 0; id < SKINS; id++) {
                skin.set(id);
                expect.that(skin.id).is(id);
                seen.add(rgb(skin.ink(0.5)));
                skin.write(bytes, 0);
                waters.add(<f64>Buffer.readf32(bytes, 0) + 10 * <f64>Buffer.readf32(bytes, 4) + 100 * <f64>Buffer.readf32(bytes, 8));
                // The Toss build shows the page inverted, so every water must stay dark.
                for (let c = 0; c < 3; c++) expect.that(Buffer.readf32(bytes, c * 4)).lessThan(0.06);
            }
            expect.that(seen.size).is(SKINS);
            expect.that(waters.size).is(SKINS);
            skin.set(0);
            expect.that(rgb(skin.ink(0.5))).is(first);
        });
    }
}
