import Metal
import simd

/// A video to be sampled by the lens pass itself (`DirectVideoPolicy`): a copy of its picture
/// (the lens pass runs on its own queue, beside the next frame's conversion) and the two eyes'
/// uniforms as the scene pass would have had them.
struct DirectVideo: @unchecked Sendable {
    let texture: MTLTexture
    let uniforms: [SceneUniforms]
}

/// Compiled after `shaderSource`, as a library of its own: a mistake here leaves the app as it is,
/// only without "Direct". The mapping repeats the video's in `scene_fs`: keep the two in step.
let directVideoShaderSource = """

static float3 direct_video(float2 at, float eye, constant SceneUniforms &u, texture2d<float> tex, sampler smp) {
    float3 seen = float3(mix(u.tanLRUD.x, u.tanLRUD.y, at.x), mix(u.tanLRUD.z, u.tanLRUD.w, at.y), -1.0);
    float3x3 rot = float3x3(u.rotation[0].xyz, u.rotation[1].xyz, u.rotation[2].xyz);
    float3 d = normalize(rot * seen);
    float3 v = (u.videoFromWorld * float4(d, 0.0)).xyz;
    float zoom = max(u.videoParams.w, 0.1);
    if (abs(zoom - 1.0) > 0.001) {
        float back = 1.0 / zoom - 1.0;
        float ahead = back * v.z;
        float t = -ahead + sqrt(max(ahead * ahead + 1.0 - back * back, 0.0));
        v = normalize(float3(0.0, 0.0, back) + t * v);
    }
    if (u.videoParams.y > 0.5 && u.videoView.x < 0.5 && u.videoView.w != 0.0) {
        float turn = eye < 0.5 ? u.videoView.w : -u.videoView.w;
        v = float3(v.x * cos(turn) - v.z * sin(turn), v.y, v.z * cos(turn) + v.x * sin(turn));
    }
    v = (u.videoTilt * float4(v, 0.0)).xyz;
    if (u.videoParams.y > 0.5 && u.videoView.x < 0.5 && eye > 0.5 && any(u.videoAlign.xy != float2(0.0))) {
        float flatness = abs(u.videoView.z) <= 0.001 ? 0.0 : u.videoView.z > 0.0 ? u.videoView.z
            : smoothstep(45.0, 65.0, abs(atan2(v.x, -v.z)) * 180.0 / M_PI_F);
        float a = -u.videoAlign.x * (1.0 - flatness), b = -u.videoAlign.y * (1.0 - flatness);
        v = float3(v.x * cos(b) - v.y * sin(b), v.x * sin(b) + v.y * cos(b), v.z);
        v = float3(v.x, v.y * cos(a) - v.z * sin(a), v.y * sin(a) + v.z * cos(a));
    }
    int kind = int(u.videoParams.x + 0.5);
    float2 uv;
    if (kind == 3) {
        float theta = acos(clamp(-v.z, -1.0, 1.0));
        if (theta > u.videoParams.z * 0.5) return float3(0.0);
        float r = fisheye_radius(theta, u.videoParams.z, u.videoAlign.z);
        float phi = atan2(v.y, v.x);
        uv = float2(0.5 + r * cos(phi), 0.5 - r * sin(phi));
    } else {
        float lon = atan2(v.x, -v.z);
        float lat = asin(clamp(v.y, -1.0, 1.0));
        if (kind == 2) {
            if (abs(lon) > M_PI_F * 0.5) return float3(0.0);
            uv = float2(0.5 + lon / M_PI_F, 0.5 - lat / M_PI_F);
        } else {
            uv = float2(0.5 + lon / (2.0 * M_PI_F), 0.5 - lat / M_PI_F);
        }
    }
    int stereo = int(u.videoParams.y + 0.5);
    float videoEye = u.videoView.x > 0.5 ? 0.0 : eye;
    if (stereo == 1) uv.x = (videoEye + uv.x) * 0.5;
    else if (stereo == 2) uv.y = (videoEye + uv.y) * 0.5;
    bool sharp = u.videoKeyFit.w > 0.5;
    float3 color;
    if (sharp) {
        float2 lo = float2(0.0), hi = float2(1.0);
        if (stereo == 1) { lo.x = videoEye * 0.5; hi.x = lo.x + 0.5; }
        else if (stereo == 2) { lo.y = videoEye * 0.5; hi.y = lo.y + 0.5; }
        color = sharp_video(tex, smp, uv, lo, hi);
    } else {
        color = tex.sample(smp, uv, level(0.0)).rgb;
    }
    if (abs(u.videoView.z) > 0.001 && u.videoView.x < 0.5 && eye > 0.5 && stereo != 0) {
        float2 back = stereo == 1 ? float2(-0.5, 0.0) : float2(0.0, -0.5);
        float3 one;
        if (sharp) {
            float2 hi = stereo == 1 ? float2(0.5, 1.0) : float2(1.0, 0.5);
            one = sharp_video(tex, smp, uv + back, float2(0.0), hi);
        } else {
            one = tex.sample(smp, uv + back, level(0.0)).rgb;
        }
        float share = u.videoView.z > 0.0 ? u.videoView.z
            : smoothstep(45.0, 65.0, abs(atan2(v.x, -v.z)) * 180.0 / M_PI_F);
        color = mix(color, one, share);
    }
    return color * u.videoView.y * u.highlight.y;
}

static float direct_channel(float2 uv, float2 lens, float eye, int c, constant SceneUniforms &u,
                            texture2d<float> tex, texture2d<float> hud, float4 tangents,
                            constant float4 *overlay, sampler smp) {
    if (any(lens < 0.0) || any(lens > 1.0)) return 0.0;
    float value = direct_video(uv, eye, u, tex, smp)[c];
    if (overlay[1].z > 0.5) {
        float4 instrument = performanceHUD(hud, smp, lens, eye, tangents, overlay);
        value = instrument[c] + value * (1.0 - instrument.a);
    }
    return value;
}

fragment float4 direct_video_fs(DistortOut in [[stage_in]],
                                texture2d<float> video [[texture(0)]],
                                texture2d<float> hud [[texture(1)]],
                                constant float4 *overlay [[buffer(0)]],
                                constant SceneUniforms *eyes [[buffer(1)]],
                                sampler smp [[sampler(0)]]) {
    constant SceneUniforms &u = eyes[in.eye < 0.5 ? 0 : 1];
    return float4(direct_channel(in.uvR, in.lensR, in.eye, 0, u, video, hud, in.tangents, overlay, smp),
                  direct_channel(in.uvG, in.lensG, in.eye, 1, u, video, hud, in.tangents, overlay, smp),
                  direct_channel(in.uvB, in.lensB, in.eye, 2, u, video, hud, in.tangents, overlay, smp), 1.0);
}
"""
