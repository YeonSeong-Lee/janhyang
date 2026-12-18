// Turns the medium's state into what is seen: dark water lit from its
// slope, with ink glowing from cold to hot by how hard it was struck. The
// colours are the skin's palette, which skin.as writes.
//
// The state is sampled at this fragment's own position in the canvas, as a
// fraction of the canvas, so it lines up with the state texture's storage on
// every backend.

struct Show {
    // Size of the canvas in pixels.
    canvas: vec2<f32>,
    // 0.5 on an 8 bit state, 0 on a float one.
    bias: f32,
    // 1 draws the diagnostic markers.
    debug: f32,
    // Feature bits for the diagnostic strip: 1 half float, 2 float.
    features: f32,
    pondTime: f32,
    pad1: f32,
    pad2: f32,
    // The skin: the water, the light glancing off it, and the ink from cold
    // to hot. Only rgb is used.
    water: vec4<f32>,
    glance: vec4<f32>,
    cold: vec4<f32>,
    cool: vec4<f32>,
    warm: vec4<f32>,
    hot: vec4<f32>,
};

@group(0) @binding(0) var<uniform> show: Show;
@group(0) @binding(1) var state: texture_2d<f32>;
@group(0) @binding(2) var stateSampler: sampler;

struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) scene: vec2<f32>,
};

@vertex
fn vs_main(@builtin(vertex_index) index: u32) -> VertexOutput {
    var corners = array<vec2<f32>, 3>(vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
    let clip = corners[index];
    var out: VertexOutput;
    out.position = vec4<f32>(clip, 0.0, 1.0);
    out.scene = vec2<f32>(clip.x * 0.5 + 0.5, 0.5 - clip.y * 0.5);
    return out;
}

fn heightAt(uv: vec2<f32>) -> f32 {
    return textureSampleLevel(state, stateSampler, uv, 0.0).r - show.bias;
}

// Cold to hot, as skin.as blends the same four colours for the strings.
fn inkColor(amount: f32) -> vec3<f32> {
    let cold = show.cold.rgb;
    let cool = show.cool.rgb;
    let warm = show.warm.rgb;
    let hot = show.hot.rgb;
    let a = clamp(amount, 0.0, 1.0);
    if (a < 0.33) {
        return mix(cold, cool, a / 0.33);
    }
    if (a < 0.66) {
        return mix(cool, warm, (a - 0.33) / 0.33);
    }
    return mix(warm, hot, (a - 0.66) / 0.34);
}

// A moon mirrored in rippled water. Work in short-side units so its
// reflection stays round when the player goes from portrait to landscape.
fn moonlight(uv: vec2<f32>, slope: vec2<f32>) -> vec3<f32> {
    let t = show.pondTime;
    let scale = show.canvas / min(show.canvas.x, show.canvas.y);
    let center = vec2<f32>(0.784, select(0.255, 0.295, scale.y > 1.25));
    let p = (uv - center) * scale;
    let y = p.y;
    let swell = sin(y * 99.0 + t * 0.63 + p.x * 7.0);
    let chop = sin(y * 321.0 - t * 0.87 + swell * 1.6);
    let fine = sin(y * 570.0 + t * 1.15 + 1.7 * chop + p.x * 26.0);
    let wave = 0.54 * swell + 0.31 * chop + 0.15 * fine;
    let q = p + clamp(slope * 0.86, vec2(-0.09), vec2(0.09))
        + vec2(wave * (0.006 + 0.048 * smoothstep(-0.04, 0.14, y)), 0.002 * chop);
    let r = length(q);
    let disc = 1.0 - smoothstep(0.053, 0.057, r);
    let corona = 0.24 * exp(-abs(r - 0.067) * 750.0) + 0.07 * exp(-abs(r - 0.073) * 450.0);
    let gold = mix(show.hot.rgb, vec3(1.0, 0.82, 0.55), 0.74);
    // Broad moving bands of reflected light, in the same coordinates as
    // the moon. Keep the middle dark enough to see a string in every skin.
    let a = p.x + 0.21 * y + 0.16 * sin(y * 4.0 + t * 0.31) + 0.42 * slope.x;
    let b = y + 0.26 * cos(a * 3.78 - t * 0.22) + 0.42 * slope.y;
    let rays = sin(9.0 * a + b + t * 0.42) + sin(11.0 * b + 2.4 * a + t * 0.31);
    let caustic = (0.016 + 0.048 / (1.0 + 45.0 * rays * rays)) * (0.63 + 0.37 * cos(6.0 * b + t * 0.41));
    let path = exp(-abs(q.x) * 18.0 - abs(y) * 3.9) * smoothstep(0.0, 0.09, y);
    let glitter = smoothstep(0.42, 0.85, wave + fine * 0.29);
    let pearl = mix(show.hot.rgb, show.cool.rgb, 0.16);
    let haze = exp(-r * 5.8);
    let veil = (1.0 - smoothstep(0.06, 0.77, length(uv - vec2(0.48, 0.39))));
    return show.glance.rgb * (0.18 * veil + 0.36 * haze + caustic + path * (0.19 + 0.11 * wave))
        + gold * (corona + disc * (0.64 + 0.07 * wave + 0.045 * swell) + 0.25 * exp(-r * 14.0)
            + path * glitter * 0.69) + pearl * disc * 0.15;
}

@fragment
fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {
    let uv = in.position.xy / show.canvas;
    let texel = 1.0 / vec2<f32>(textureDimensions(state));
    let here = textureSampleLevel(state, stateSampler, uv, 0.0);
    let ink = here.b;

    // Slope of the surface, for a light glancing across it.
    let dx = heightAt(uv + vec2<f32>(texel.x, 0.0)) - heightAt(uv - vec2<f32>(texel.x, 0.0));
    let dy = heightAt(uv + vec2<f32>(0.0, texel.y)) - heightAt(uv - vec2<f32>(0.0, texel.y));
    let normal = normalize(vec3<f32>(-dx * 6.0, -dy * 6.0, 1.0));
    let light = normalize(vec3<f32>(-0.4, -0.6, 0.7));
    let glance = pow(max(dot(normal, light), 0.0), 24.0);

    var color = show.water.rgb + show.glance.rgb * glance * 0.6;
    if (show.pondTime >= 0.0) {
        color += moonlight(uv, vec2(dx, dy));
        // Make the smaller sympathetic waves legible even on dark displays.
        color += show.cool.rgb * min(length(vec2(dx, dy)) * 1.8, 0.26);
    }
    // Ease only the brightest overlapping wakes below the white strings.
    let energy = ink * ink * 1.4;
    let excess = max(0.0, energy - 0.32);
    let soft = min(energy, 0.32) + excess / (1.0 + 4.0 * excess);
    color += inkColor(ink) * select(energy, soft, show.pondTime >= 0.0);

    if (show.debug > 0.5) {
        // A white square in the scene's top left corner shows which way up
        // the scene arrives; a strip beside it shows the feature bits.
        if (in.scene.x < 0.02 && in.scene.y < 0.035) {
            color = vec3<f32>(1.0, 1.0, 1.0);
        }
        if (in.scene.y < 0.035 && in.scene.x > 0.03 && in.scene.x < 0.05) {
            color = select(vec3<f32>(0.6, 0.0, 0.0), vec3<f32>(0.0, 0.8, 0.2), show.features >= 1.0);
        }
        if (in.scene.y < 0.035 && in.scene.x > 0.06 && in.scene.x < 0.08) {
            color = select(vec3<f32>(0.6, 0.0, 0.0), vec3<f32>(0.0, 0.8, 0.2), show.features >= 2.0);
        }
    }

    return vec4<f32>(color, 1.0);
}
