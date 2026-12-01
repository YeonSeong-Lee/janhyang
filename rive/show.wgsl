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
    pad0: f32,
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
    color += inkColor(ink) * ink * ink * 1.4;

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
