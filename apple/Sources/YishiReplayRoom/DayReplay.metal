// Shaders of the day replay room: surfaces, the view outside the window, and the effects over RealityKit's image.
// Several terms port three.js (MIT, see docs/third-party-notices.md) so the room matches the approved prototype.
#include <metal_stdlib>
#include <RealityKit/RealityKit.h>
using namespace metal;

// ---------------------------------------------------------------- shared

// RealityKit hands post effects an 8-bit image after its own tone curve. This table,
// measured with emissive patches, maps each 8-bit sRGB level back to scene light.
constant float toneTable[256] = {
  0.000000, 0.001100, 0.002200, 0.003299, 0.004399, 0.005499, 0.006113, 0.006791, 0.007488, 0.008185,
  0.008883, 0.009590, 0.010312, 0.011054, 0.011820, 0.012609, 0.013424, 0.014264, 0.015129, 0.016019,
  0.016932, 0.017867, 0.018826, 0.019805, 0.020806, 0.021827, 0.022868, 0.023928, 0.025008, 0.026108,
  0.027227, 0.028365, 0.029522, 0.030699, 0.031895, 0.033112, 0.034348, 0.035605, 0.036883, 0.038182,
  0.039503, 0.040846, 0.042212, 0.043600, 0.045012, 0.046448, 0.047909, 0.049394, 0.050906, 0.052443,
  0.054006, 0.055597, 0.057215, 0.058861, 0.060535, 0.062239, 0.063972, 0.065735, 0.067529, 0.069353,
  0.071209, 0.073097, 0.075017, 0.076969, 0.078955, 0.080974, 0.083027, 0.085115, 0.087237, 0.089394,
  0.091587, 0.093815, 0.096080, 0.098381, 0.100719, 0.103094, 0.105507, 0.107957, 0.110446, 0.112972,
  0.115538, 0.118142, 0.120786, 0.123469, 0.126191, 0.128954, 0.131757, 0.134600, 0.137484, 0.140408,
  0.143374, 0.146381, 0.149429, 0.152520, 0.155652, 0.158826, 0.162042, 0.165301, 0.168603, 0.171947,
  0.175334, 0.178765, 0.182239, 0.185757, 0.189318, 0.192924, 0.196573, 0.200268, 0.204006, 0.207790,
  0.211618, 0.215492, 0.219411, 0.223376, 0.227387, 0.231444, 0.235547, 0.239698, 0.243895, 0.248139,
  0.252431, 0.256771, 0.261159, 0.265595, 0.270081, 0.274615, 0.279200, 0.283834, 0.288518, 0.293254,
  0.298041, 0.302879, 0.307770, 0.312713, 0.317710, 0.322761, 0.327866, 0.333026, 0.338242, 0.343513,
  0.348842, 0.354229, 0.359674, 0.365178, 0.370741, 0.376366, 0.382052, 0.387800, 0.393612, 0.399488,
  0.405430, 0.411437, 0.417512, 0.423656, 0.429869, 0.436152, 0.442508, 0.448937, 0.455440, 0.462019,
  0.468675, 0.475410, 0.482224, 0.489121, 0.496100, 0.503165, 0.510315, 0.517554, 0.524883, 0.532304,
  0.539819, 0.547429, 0.555137, 0.562944, 0.570854, 0.578868, 0.586988, 0.595217, 0.603557, 0.612011,
  0.620581, 0.629270, 0.638081, 0.647016, 0.656078, 0.665271, 0.674597, 0.684060, 0.693662, 0.703408,
  0.713300, 0.723343, 0.733539, 0.743893, 0.754408, 0.765089, 0.775939, 0.786963, 0.798165, 0.809549,
  0.821121, 0.832884, 0.844845, 0.857007, 0.869376, 0.881958, 0.894757, 0.907780, 0.921032, 0.934519,
  0.948248, 0.962225, 0.976455, 0.990947, 1.005707, 1.020742, 1.036060, 1.051668, 1.067573, 1.083785,
  1.100311, 1.117160, 1.134340, 1.151862, 1.169733, 1.187964, 1.206565, 1.225546, 1.244918, 1.264691,
  1.284878, 1.305488, 1.326535, 1.348031, 1.369989, 1.392421, 1.415342, 1.438766, 1.462706, 1.487178,
  1.512198, 1.537781, 1.563944, 1.590704, 1.618079, 1.646086, 1.674744, 1.704074, 1.734094, 1.764827,
  1.796292, 1.828513, 1.861512, 1.895313, 1.929941, 1.987839
};
static float undoToneCurve(float y) { float x = saturate(y) * 255.0; int i = min(int(x), 254); return mix(toneTable[i], toneTable[i + 1], x - i); }
static float3 srgbToLinear(float3 c) { return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045); }
static float3 linearToSrgb(float3 c) { return select(1.055 * pow(max(c, 0.0), 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308); }
static float ign(float2 p) { return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715)))); }

// ---------------------------------------------------------------- surface

constexpr sampler repeatSampler(coord::normalized, address::repeat, filter::linear, mip_filter::linear, max_anisotropy(8));

// Texels of the per-frame texture, written by DayReplayRoom.
enum Slot { sHemiSky, sHemiGround, sFront, sEnv, sFill, sStringL, sStringR, sScreen, sBulb, sDisc, sPanel, sString, sSkyTop, sSkyBottom, sSkyFar, sSkyNear, sTint };

static float3 slot(realitykit::surface_parameters p, Slot s) { return float3(p.textures().custom().read(uint2(s, 0)).rgb); }

static float pointFalloff(float3 delta, float reach, float decay) {
  float d = length(delta), w = saturate(1.0 - pow(d / reach, 4.0));
  return w * w / max(pow(d, decay), 0.01);
}

static float3 ggx(float3 n, float3 v, float3 l, float rough, float3 f0) {
  float3 h = normalize(v + l); float a = max(rough, 0.0525); a *= a; float a2 = a * a;
  float nl = saturate(dot(n, l)), nv = saturate(dot(n, v)), nh = saturate(dot(n, h)), vh = saturate(dot(v, h));
  float d = a2 / (M_PI_F * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0));
  float vis = 0.5 / max(nl * sqrt(a2 + (1.0 - a2) * nv * nv) + nv * sqrt(a2 + (1.0 - a2) * nl * nl), 1e-4);
  return (f0 + (1.0 - f0) * exp2((-5.55473 * vh - 6.98316) * vh)) * d * vis * nl;
}

constant float sh[9] = {
  3.527468, 1.474912, 1.190825, 0.168969, 0.181730, 1.212738, 0.387484, -0.170444, -1.124217
};
static float irradiance(float3 n) {
  return sh[0] * 0.886227 + 2.0 * 0.511664 * (sh[1] * n.y + sh[2] * n.z + sh[3] * n.x)
    + 2.0 * 0.429043 * (sh[4] * n.x * n.y + sh[5] * n.y * n.z + sh[7] * n.x * n.z) + sh[6] * (0.743125 * n.z * n.z - 0.247708) + sh[8] * 0.429043 * (n.x * n.x - n.y * n.y);
}
static float radianceAlong(float3 r) {
  return max(0.0, sh[0] * 0.282095 + 0.8 * 0.488603 * (sh[1] * r.y + sh[2] * r.z + sh[3] * r.x));
}

static float3 sky(realitykit::surface_parameters p, float2 uv, float hour, float time);

[[visible]] void replaySurface(realitykit::surface_parameters p) {
  auto g = p.geometry(); auto s = p.surface();
  float4 cfg = p.uniforms().custom_parameter();            // bump scale, bump repeat ratio, kind, exposure
  int packed = int(cfg.z + 0.5), kind = packed % 10, tintIndex = packed / 10; float exposure = 0.5;
  float2 uv = g.uv0();
  s.set_ambient_occlusion(0);
  if (kind >= 2) {
    float3 c = float3(1);
    if (kind == 2) c = slot(p, sBulb);
    else if (kind == 3) c = slot(p, sDisc);
    else if (kind == 4) c = slot(p, sPanel);
    else if (kind == 5) { c = sky(p, uv, cfg.x, cfg.y); }
    else if (kind == 7) { half4 t = p.textures().base_color().sample(repeatSampler, float2(uv.x, 1.0 - uv.y)); c = srgbToLinear(float3(t.rgb)); s.set_opacity(t.a); }
    if (kind == 3) s.set_opacity(0.5);
    s.set_base_color(0); s.set_specular(0); s.set_roughness(1); s.set_metallic(0);
    s.set_emissive_color(half3(c * exposure));
    return;
  }

  float3 base = srgbToLinear(g.color().rgb);
  if (tintIndex > 0) base *= slot(p, Slot(sTint + tintIndex - 1));
  float2 texUV = float2(uv.x, 1.0 - uv.y);
  if (cfg.w >= 2.0) base *= srgbToLinear(float3(p.textures().base_color().sample(repeatSampler, texUV).rgb));
  float rough = g.uv1().x, metal = g.uv1().y;

  float3 geoN = normalize(g.normal()), n = geoN, view = normalize(g.view_direction()), pos = g.world_position();
  float facing = dot(n, view) < 0.0 ? -1.0 : 1.0;
  if (fmod(cfg.w, 2.0) < 0.5) facing = 1.0;                            // single-sided surfaces never flip
  n *= facing;
  if (cfg.x > 0.0) {                                        // three.js perturbNormalArb
    float2 buv = float2(uv.x, 1.0 - uv.y) * cfg.y;
    float2 dx = dfdx(buv), dy = dfdy(buv);
    auto height = p.textures().normal();
    float h = height.sample(repeatSampler, buv).r;
    float2 dh = cfg.x * float2(height.sample(repeatSampler, buv + dx).r - h, height.sample(repeatSampler, buv + dy).r - h);
    float3 sx = normalize(dfdx(pos)), sy = normalize(dfdy(pos));
    float3 r1 = cross(sy, n), r2 = cross(n, sx); float det = dot(sx, r1);
    n = normalize(abs(det) * n - sign(det) * (dh.x * r1 + dh.y * r2));
    float3 t = normalize(g.tangent()), b = normalize(g.bitangent());
    s.set_normal(normalize(float3(dot(n, t), dot(n, b), dot(n, geoN))));
  }

  float3 nx = dfdx(geoN), ny = dfdy(geoN);                  // widen highlights on thin rods so they do not sparkle
  rough = pow(saturate(pow(rough, 4.0) + min(dot(nx, nx) + dot(ny, ny), 0.5) * 0.5), 0.25);

  float3 diffuse = base * (1.0 - metal), f0 = mix(float3(0.04), base, metal);
  float3 frontDir = normalize(float3(4, 4, 6)), envScale = slot(p, sEnv);
  float3 light = mix(slot(p, sHemiGround), slot(p, sHemiSky), 0.5 * n.y + 0.5) + slot(p, sFront) * saturate(dot(n, frontDir)) + irradiance(n) * envScale.x;
  float3 spec = slot(p, sFront) * ggx(n, view, frontDir, rough, f0);
  struct Point { float3 at; float reach, decay; Slot slot; };
  const Point points[4] = {{float3(-0.75, 1.35, -0.35), 3.6, 1.6, sFill}, {float3(-1.1, 2.1, -1.0), 5.0, 1.3, sStringL}, {float3(1.5, 2.15, -1.15), 4.0, 1.3, sStringR}, {float3(-0.85, 0.94, -0.42), 1.6, 1.7, sScreen}};
  for (int i = 0; i < 4; i++) {
    float3 power = slot(p, points[i].slot); if (all(power <= 0.0)) continue;
    float3 delta = points[i].at - pos, l = normalize(delta); power *= pointFalloff(delta, points[i].reach, points[i].decay);
    light += power * saturate(dot(n, l)); spec += power * ggx(n, view, l, rough, f0);
  }
  float nv = saturate(dot(n, view));                        // split-sum approximation (Karis)
  float4 r = rough * float4(-1, -0.0275, -0.572, 0.022) + float4(1, 0.0425, 1.04, -0.04);
  float a004 = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y; float2 ab = float2(-1.04, 1.04) * a004 + r.zw;
  spec += (f0 * ab.x + ab.y) * mix(radianceAlong(reflect(-view, n)), irradiance(n) / M_PI_F, rough) * envScale.x;
  float3 color = diffuse * light / M_PI_F + spec;
  if (kind == 1) color += slot(p, sString);

  // Break up the 8-bit steps of the image RealityKit hands to the post effect.
  float3 shown = max(color * exposure, 1e-4);
  color += (ign(g.screen_position().xy) - 0.5) * 0.010 * sqrt(shown) / exposure;
  s.set_emissive_color(half3(max(color, 0.0) * exposure));

  // Native sun and lamp. RealityKit's rough diffuse is not Lambertian, a mid roughness is.
  s.set_base_color(half3(base)); s.set_metallic(half(metal));
  bool glossy = rough < 0.6 || metal > 0.1;
  s.set_roughness(half(glossy ? max(rough, 0.2) : 0.45)); s.set_specular(glossy ? 0.9 : 0.0);
}

// Seen by the sun's orthographic shadow pass, collapsed for the perspective camera.
[[visible]] void replayShadowOnly(realitykit::geometry_parameters p) {
  if (abs(p.uniforms().view_to_projection()[3][3]) < 0.5) p.geometry().set_model_position_offset(float3(0, -1000, 0) - p.geometry().model_position() * 0.999);
}

// ---------------------------------------------------------------- window view, a port of the prototype's 2D canvas

static float3 over(float3 dst, float3 src, float a) { return mix(dst, src, saturate(a)); }
static float disc2(float2 p, float2 c, float r, float aa) { return saturate((r - length(p - c)) / aa + 0.5); }
static float box2(float2 p, float x, float y, float w, float h, float2 aa) {
  float2 lo = saturate((p - float2(x, y)) / aa + 0.5), hi = saturate((float2(x + w, y + h) - p) / aa + 0.5); return lo.x * lo.y * hi.x * hi.y;
}
static float3 sky(realitykit::surface_parameters params, float2 uv, float h, float time) {
  float2 p = float2(uv.x * 512.0, (1.0 - uv.y) * 420.0), aa = max(fwidth(p), 0.25); float a1 = max(aa.x, aa.y);
  float3 c = mix(slot(params, sSkyTop), slot(params, sSkyBottom), saturate(p.y / 400.0));
  float night = max(1.0 - smoothstep(4.6, 6.0, h), smoothstep(18.9, 20.4, h));
  if (night > 0.0) {
    for (int i = 0; i < 46; i++) {
      float2 at = float2(fmod(i * 197.3, 512.0), fmod(i * 83.7, 250.0)); float r = 0.6 + (i % 4) * 0.35;
      if (abs(p.x - at.x) < 4.0 + a1 && abs(p.y - at.y) < 4.0 + a1) c = over(c, float3(1), night * (0.55 + 0.45 * sin(time * 1.6 + i * 2.1)) * disc2(p, at, r, a1) * min(1.0, r * 2.0 / a1));
    }
    float mk = fmod(h + 5.5, 24.0) / 12.0; float2 m = float2(80.0 + mk * 360.0, 175.0 - sin(saturate(mk) * M_PI_F) * 95.0);
    c = over(c, float3(210, 222, 255) / 255.0, night * 0.5 * saturate(1.0 - (length(p - m) - 8.0) / 72.0));
    c = over(c, float3(244, 241, 226) / 255.0, night * disc2(p, m, 21.0, a1));
    c = over(c, float3(138, 138, 160) / 255.0, night * 0.12 * max(disc2(p, m + float2(-6, -4), 5.0, a1), disc2(p, m + float2(7, 6), 4.0, a1)));
  }
  float k = (h - 5.7) / 13.0;
  if (k > 0.0 && k < 1.0) {
    float2 at = float2(40.0 + k * 430.0, 330.0 - sin(k * M_PI_F) * 270.0); float t = saturate((length(p - at) - 6.0) / 124.0);
    float3 glow = t < 0.2 ? mix(float3(255, 246, 214), float3(255, 232, 180), t / 0.2) : mix(float3(255, 232, 180), float3(255, 225, 170), (t - 0.2) / 0.8);
    c = over(c, glow / 255.0, t < 0.2 ? mix(0.95, 0.5, t / 0.2) : mix(0.5, 0.0, (t - 0.2) / 0.8));
    c = over(c, float3(255, 251, 233) / 255.0, disc2(p, at, 22.0, a1));
  }
  float cloud = (0.75 * (1.0 - night) + 0.07) * 0.85;
  const float3 clouds[3] = {float3(0, 120, 1), float3(230, 75, 0.75), float3(390, 165, 0.85)}, puffs[4] = {float3(0, 0, 24), float3(26, -10, 30), float3(58, -3, 25), float3(84, 5, 16)};
  for (int i = 0; i < 3; i++) for (int j = 0; j < 4; j++) {
    float2 at = float2(fmod(clouds[i].x + h * 46.0, 700.0) - 90.0, clouds[i].y) + puffs[j].xy * clouds[i].z;
    float t = length(p - at) / (puffs[j].z * clouds[i].z * 1.5);
    if (t < 1.0) c = over(c, float3(1), cloud * (t < 0.45 ? mix(0.95, 0.7, t / 0.45) : mix(0.7, 0.0, (t - 0.45) / 0.55)));
  }
  float3 far = slot(params, sSkyFar), near = slot(params, sSkyNear);
  float lit = max(smoothstep(18.0, 19.6, h) * (1.0 - 0.72 * smoothstep(22.2, 24.0, h)), 0.28 * (1.0 - smoothstep(5.0, 6.6, h)));
  for (int i = 0; i < 15; i++) c = over(c, far, box2(p, i * 38 - 14 + 16, 316.0 - (42 + (i * 53) % 67) * 1.15, 34 + (i * 17) % 12, 300, aa));
  for (int i = 0; i < 15; i++) c = over(c, near, box2(p, i * 38 - 14, 362.0 - (42 + (i * 53) % 67), 34 + (i * 17) % 12, 300, aa));
  if (lit > 0.02) for (int i = 0; i < 15; i++) {
    float2 q = p - float2(i * 38 - 14 + 6, 370.0 - (42 + (i * 53) % 67));
    if (q.x < -2.0 || q.x > 26.0 || q.y < -2.0 || q.y > 70.0) continue;
    int col = clamp(int(floor((q.x + 2.0) / 9.0)), 0, 2), row = clamp(int(floor((q.y + 2.0) / 15.0)), 0, 4);
    if (float((i * 31 + row * 17 + col * 7) % 10) < 6.0 * lit + 0.2) c = over(c, float3(255, 217, 140) / 255.0, min(1.0, lit * 1.3) * box2(q, col * 9, row * 15, 4.5, 7, aa));
  }
  return srgbToLinear(c) * float3(1.25, 1.25, 1.3);
}

// ---------------------------------------------------------------- post effect

struct Frame {
  float4x4 cameraToWorld;
  float4 projection;      // xScale, yScale
  float4 size;            // width, height, 1/width, 1/height
  float4 background;      // linear rgb
  float4 beamDirection;   // xyz, strength
  float4 beamColor;       // rgb, dust opacity
  float4 steam;           // xyz, opacity flag
  float4 clock;           // idle seconds
};

static float3 viewPoint(float2 uv, float z, float4 proj) { return float3((uv.x * 2.0 - 1.0) * z / proj.x, (1.0 - uv.y * 2.0) * z / proj.y, -z); }

// RealityKit's own depth is empty on the iOS simulator while its image is antialiased, so the room draws its distance itself.
struct DistanceVertex { float4 position [[position]]; float distance; };
struct PositionOnly { float3 position [[attribute(0)]]; };

vertex DistanceVertex replayDistanceVertex(PositionOnly in [[stage_in]], constant float4x4 &matrix [[buffer(1)]]) {
  DistanceVertex out; out.position = matrix * float4(in.position, 1.0); out.distance = out.position.w; return out;
}
fragment float replayDistanceFragment(DistanceVertex in [[stage_in]]) { return in.distance; }

constexpr sampler depthSampler(coord::normalized, address::clamp_to_edge, filter::nearest);
constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);

static float3 depthNormal(texture2d<float> depth, uint2 id, float3 c, constant Frame &f) {
  int2 top = int2(depth.get_width(), depth.get_height()) - 1; float2 px = 1.0 / float2(top + 1);
  auto at = [&](int2 o) { return depth.read(uint2(clamp(int2(id) + o, int2(0), top))).r; };
  auto point = [&](int2 o, float z) { return viewPoint((float2(int2(id) + o) + 0.5) * px, z, f.projection); };
  float z = -c.z, l1 = at(int2(-1, 0)), l2 = at(int2(-2, 0)), r1 = at(int2(1, 0)), r2 = at(int2(2, 0)), t1 = at(int2(0, -1)), t2 = at(int2(0, -2)), b1 = at(int2(0, 1)), b2 = at(int2(0, 2));
  float3 dx = abs(2.0 * l1 - l2 - z) < abs(2.0 * r1 - r2 - z) ? c - point(int2(-1, 0), l1) : point(int2(1, 0), r1) - c;
  float3 dy = abs(2.0 * b1 - b2 - z) < abs(2.0 * t1 - t2 - z) ? c - point(int2(0, 1), b1) : point(int2(0, -1), t1) - c;
  return normalize(cross(dx, dy));
}

// Ground truth ambient occlusion with the prototype's settings (three.js GTAOPass).
kernel void replayOcclusion(texture2d<float> depth [[texture(0)]], texture2d<float, access::write> out [[texture(1)]], constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
  float z = depth.read(id).r; if (z > 100.0) { out.write(float4(1, 0, 0, 0), id); return; }
  float2 px = 1.0 / float2(depth.get_width(), depth.get_height());
  float3 pos = viewPoint((float2(id) + 0.5) * px, z, f.projection), n = depthNormal(depth, id, pos, f), view = normalize(-pos);
  const float radius = 0.34, thickness = 1.2; const int directions = 3, steps = 8;
  // Leaves are thin and far from the wall: at full weight they draw a dark halo behind the plant.
  float4x4 world = f.cameraToWorld; float3 at = (world * float4(pos, 1)).xyz; bool nearPlant = at.x < -1.2 && at.z > 0.2 && at.y > 0.2;
  float spin = ign(float2(id)) * M_PI_F, jitter = 0.5 + 0.5 * ign(float2(id) + float2(47.0, 17.0)), ao = 0.0;
  for (int i = 0; i < directions; i++) {
    float angle = spin + float(i) / directions * M_PI_F; float3 dir = float3(cos(angle), sin(angle), 0.0);
    float3 bitangent = normalize(cross(dir, view)), tangent = cross(bitangent, view), slice = normalize(n - bitangent * dot(n, bitangent)), across = cross(slice, bitangent);
    float2 horizon = float2(dot(view, across), dot(view, -across));
    for (int j = 0; j < steps; j++) {
      float3 offset = dir * radius * jitter * pow(float(j + 1) / steps, 1.4);
      for (int side = 0; side < 2; side++) {
        float3 q = side == 0 ? pos + offset : pos - offset; float2 uv = float2(q.x * f.projection.x / -q.z * 0.5 + 0.5, 0.5 - q.y * f.projection.y / -q.z * 0.5);
        float3 delta = viewPoint(uv, depth.sample(depthSampler, uv).r, f.projection) - pos;
        float weight = 2.0 / float(j + 2);
        if (nearPlant) { float3 leaf = (world * float4(pos + delta, 1)).xyz; if (leaf.z > (leaf.y > 0.95 ? 0.25 : 0.75) && leaf.y > 0.62 && leaf.x > -2.26) weight *= 0.35; }
        if (abs(delta.z) < thickness && dot(delta, delta) > 1e-10) horizon[side] += max(0.0, (dot(view, normalize(delta)) - horizon[side]) * weight);
      }
    }
    horizon = clamp(horizon, -1.0, 1.0); float2 sine = sqrt(1.0 - horizon * horizon);
    ao += dot(slice, tangent) * 0.5 * (acos(horizon.y) - acos(horizon.x) + sine.x * horizon.x - sine.y * horizon.y) + dot(slice, view) * 0.5 * (2.0 - dot(horizon, horizon));
  }
  out.write(float4(pow(saturate(ao / directions), 1.25), 0, 0, 0), id);
}

kernel void replayOcclusionBlur(texture2d<float> source [[texture(0)]], texture2d<float> depth [[texture(1)]], texture2d<float, access::write> out [[texture(2)]], constant Frame &f [[buffer(0)]], constant int &stride [[buffer(1)]], uint2 id [[thread_position_in_grid]]) {
  float z = depth.read(id).r; if (z > 100.0) { out.write(float4(1, 0, 0, 0), id); return; }
  int2 top = int2(depth.get_width(), depth.get_height()) - 1; float2 px = 1.0 / float2(top + 1);
  float3 pos = viewPoint((float2(id) + 0.5) * px, z, f.projection), n = depthNormal(depth, id, pos, f); float sum = 0.0, total = 0.0;
  for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
    int2 at = clamp(int2(id) + int2(x, y) * stride, int2(0), top); float zz = depth.read(uint2(at)).r;
    float plane = abs(dot(viewPoint((float2(at) + 0.5) * px, zz, f.projection) - pos, n)), w = exp(-float(x * x + y * y) * 0.22) * exp(-plane * plane * 6000.0);
    sum += source.read(uint2(at)).r * w; total += w;
  }
  out.write(float4(sum / max(total, 1e-5), 0, 0, 0), id);
}

static float softSprite(float r) { return r >= 1.0 ? 0.0 : (r < 0.5 ? mix(1.0, 0.42, r * 2.0) : mix(0.42, 0.0, r * 2.0 - 1.0)); }

// Back to scene light: undo the tone curve, composite the backdrop, apply occlusion, add beams and steam.
kernel void replayScene(texture2d<float> source [[texture(0)]], texture2d<float> occlusion [[texture(1)]], texture2d<float> depth [[texture(2)]], texture2d<float, access::write> out [[texture(3)]], constant Frame &f [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
  float4 src = source.read(id); float2 uv = (float2(id) + 0.5) * f.size.zw; float z = depth.sample(depthSampler, uv).r;
  float3 e = linearToSrgb(src.rgb), c = float3(undoToneCurve(e.r), undoToneCurve(e.g), undoToneCurve(e.b)) / 0.5;
  float3 origin = f.cameraToWorld[3].xyz, ray = (f.cameraToWorld * float4(viewPoint(uv, 1.0, f.projection), 0.0)).xyz;   // unit view depth
  float3 backdrop = f.background.rgb; float ground = (-0.2 - origin.y) / ray.y;
  if (ground > 0.0) { float3 q = origin + ray * ground; float r = length(float2((q.x - 0.15) / 4.2, (q.z - 0.15) / 3.4)); backdrop = mix(backdrop, float3(40, 24, 14) / 255.0, 0.5 * softSprite(r)); }
  float shade = occlusion.read(id).r, nearest = z, farthest = z;   // color is antialiased, depth is not: an edge pixel already holds some of the shaded surface behind it, so it takes the darker side
  const int2 ring[4] = {int2(1, 0), int2(-1, 0), int2(0, 1), int2(0, -1)}; int2 top = int2(source.get_width(), source.get_height()) - 1;
  for (int i = 0; i < 4; i++) { uint2 q = uint2(clamp(int2(id) + ring[i], int2(0), top)); float d = depth.read(q).r; if (d > 100.0) continue; nearest = min(nearest, d); farthest = max(farthest, d); }
  if (farthest - nearest > 0.06 && z < 100.0) { float dark = shade; for (int i = 0; i < 4; i++) { uint2 q = uint2(clamp(int2(id) + ring[i], int2(0), top)); if (depth.read(q).r < 100.0) dark = min(dark, occlusion.read(q).r); } shade = mix(shade, dark, 0.65); }
  c = c * mix(1.0, shade, src.a) + backdrop * (1.0 - src.a);
  if (f.steam.w > 0.0) for (int i = 0; i < 6; i++) {
    float a = fract(f.clock.x * 0.4 + i / 6.0); float3 at = f.steam.xyz + float3(sin(a * 5.0 + i) * 0.018, 0.1 + a * 0.24, 0.0);
    float3 local = (transpose(float3x3(f.cameraToWorld[0].xyz, f.cameraToWorld[1].xyz, f.cameraToWorld[2].xyz)) * (at - origin)); if (-local.z > z) continue;
    float r = length(viewPoint(uv, -local.z, f.projection).xy - local.xy) / ((0.045 + a * 0.09) * 0.5); c = mix(c, float3(1), softSprite(r) * f.steam.w * sin(a * M_PI_F));
  }
  if (f.beamDirection.w > 1e-6) {                   // 44 parallel sheets behind the window, as in the prototype
    float3 dir = f.beamDirection.xyz; float slope = dir.x / dir.z, start = origin.x - slope * (origin.z + 1.68), rate = ray.x - slope * ray.z, sum = 0.0;
    for (int i = 0; i < 44; i++) {
      float k = (i + 0.5) / 44.0, t = (-0.95 + (k - 0.5) * 1.4 - start) / rate; if (t <= 0.0 || t > z) continue;
      float3 q = origin + ray * t; float along = (q.z + 1.68) / dir.z, y = q.y - dir.y * along; if (along < 0.0 || along > 2.7 || y < 1.02 || y > 2.16) continue;
      sum += (1.0 - along / 2.7) * (sin(k * M_PI_F) * 0.4 + 0.6) * (abs(k - 0.5) < 0.04 ? 0.2 : 1.0);
    }
    c += f.beamColor.rgb * sum * f.beamDirection.w;
  }
  out.write(float4(c, 1), id);
}

kernel void replayDust(texture2d<float, access::read_write> scene [[texture(0)]], texture2d<float> depth [[texture(1)]], constant Frame &f [[buffer(0)]], uint id [[thread_position_in_grid]]) {
  auto rn = [](float i) { float x = sin(i * 127.1 + 11.7) * 43758.5453; return x - floor(x); };
  float i = id, t = f.clock.x, l = fmod(rn(i + 7) * 2.3 + t * 0.02 * (1.0 + rn(i)), 2.3); float3 dir = f.beamDirection.xyz;
  float3 p = float3(-0.95 + (rn(i) - 0.5) * 1.35, 1.06 + rn(i + 3) * 1.06, -1.66) + dir * l + float3(sin(t * 0.3 + i), sin(t * 0.23 + i * 2.0), 0) * 0.05;
  float3 v = transpose(float3x3(f.cameraToWorld[0].xyz, f.cameraToWorld[1].xyz, f.cameraToWorld[2].xyz)) * (p - f.cameraToWorld[3].xyz);
  float2 uv = float2(v.x * f.projection.x / -v.z * 0.5 + 0.5, 0.5 - v.y * f.projection.y / -v.z * 0.5) ; if (any(uv <= 0.0) || any(uv >= 1.0) || depth.sample(depthSampler, uv).r < -v.z) return;
  uint2 at = uint2(uv * f.size.xy); float4 c = scene.read(at); c.rgb += float3(1.0, 0.79, 0.51) * f.beamColor.w * min(1.0, f.size.y / 1000.0) * 0.25; scene.write(c, at);
}

kernel void replayBright(texture2d<float> source [[texture(0)]], texture2d<float, access::write> out [[texture(1)]], uint2 id [[thread_position_in_grid]]) {
  float3 c = source.sample(linearSampler, (float2(id) + 0.5) / float2(out.get_width(), out.get_height())).rgb;
  out.write(float4(c * smoothstep(1.7, 1.71, dot(c, float3(0.299, 0.587, 0.114))), 1), id);
}

struct Blur { int2 axis; int radius; int unused; };
kernel void replayBlur(texture2d<float> source [[texture(0)]], texture2d<float, access::write> out [[texture(1)]], constant Blur &b [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
  float2 px = 1.0 / float2(out.get_width(), out.get_height()), uv = (float2(id) + 0.5) * px; float3 sum = source.sample(linearSampler, uv).rgb; float total = 1.0;
  for (int i = 1; i < b.radius; i++) {
    float w = exp(-0.5 * i * i / float(b.radius * b.radius)); float2 o = float2(b.axis) * px * i;
    sum += (source.sample(linearSampler, uv + o).rgb + source.sample(linearSampler, uv - o).rgb) * w; total += 2.0 * w;
  }
  out.write(float4(sum / total, 1), id);
}

static float3 aces(float3 c) {
  const float3x3 in = float3x3(float3(0.59719, 0.07600, 0.02840), float3(0.35458, 0.90834, 0.13383), float3(0.04823, 0.01566, 0.83777));
  const float3x3 out = float3x3(float3(1.60475, -0.10208, -0.00327), float3(-0.53108, 1.10813, -0.07276), float3(-0.07367, -0.00605, 1.07602));
  c = in * (c * 1.05 / 0.6); return saturate(out * ((c * (c + 0.0245786) - 0.000090537) / (c * (0.983729 * c + 0.4329510) + 0.238081)));
}
// RealityKit presents its drawable as Display P3 on iOS and macOS.
static float3 srgbToP3(float3 c) {
  float3 v = srgbToLinear(c); return linearToSrgb(float3(dot(v, float3(0.8224621, 0.1775380, 0.0)), dot(v, float3(0.0331941, 0.9668058, 0.0)), dot(v, float3(0.0170827, 0.0723974, 0.9105199))));
}
kernel void replayFinish(texture2d<float> scene [[texture(0)]], array<texture2d<float>, 5> bloom [[texture(1)]], texture2d<float, access::write> out [[texture(6)]], texture2d<float> held [[texture(7)]], texture2d<float, access::write> kept [[texture(8)]], constant Frame &f [[buffer(0)]], constant float2 &options [[buffer(1)]], uint2 id [[thread_position_in_grid]]) {
  float2 uv = (float2(id) + 0.5) * f.size.zw; float3 c = scene.read(id).rgb;
  const float weights[5] = {1.0, 0.8, 0.6, 0.4, 0.2}; for (int i = 0; i < 5; i++) c += 0.2 * mix(weights[i], 1.2 - weights[i], 0.5) * bloom[i].sample(linearSampler, uv).rgb;
  float3 shown = linearToSrgb(aces(c));
  if (options.y > 0.0) shown = mix(shown, held.read(id).rgb, smoothstep(0.0, 1.0, options.y));
  if (!is_null_texture(kept)) kept.write(float4(shown, 1), id);   // only Reduce Motion fades between pictures
  shown = srgbToP3(shown); shown += (ign(float2(id) + 5.588) - 0.5) / 255.0;
  out.write(float4(options.x > 0.5 ? srgbToLinear(shown) : shown, 1), id);
}
