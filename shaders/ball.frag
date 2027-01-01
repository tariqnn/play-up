#version 460 core
// PlayUp's ball: a lit sphere with the real markings of each sport.
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform vec4 uTurn;   // rotation as a quaternion
uniform float uSport; // 0 basketball 1 football 2 tennis and padel 3 volleyball 4 running 5 cycling
uniform float uGrey;  // 0 in colour, 1 black and white

out vec4 fragColor;

vec3 turn(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
float band(float d, float w, float aa) { return 1.0 - smoothstep(w - aa, w + aa, abs(d)); }

// x: seam (0..1), yzw: colour
vec4 basketball(vec3 n, float aa) {
  float a = band(n.x, 0.016, aa);
  float b = band(n.y, 0.016, aa);
  float r = length(vec2(n.y * 0.86, n.z)); // loops around the two poles of x
  float c = band(abs(n.x) - (0.60 + 0.20 * n.y * n.y), 0.016, aa) * step(0.05, r);
  return vec4(max(max(a, b), c), 0.86, 0.35, 0.09);
}

vec4 football(vec3 n, float aa) {
  const float P = 0.5257311, Q = 0.8506508;
  float d1 = -2.0, d2 = -2.0, d3 = -2.0, d4 = -2.0;
  for (int i = 0; i < 12; i++) {
    float f = float(i);
    float s1 = mod(f, 2.0) < 1.0 ? 1.0 : -1.0;
    float s2 = mod(floor(f / 2.0), 2.0) < 1.0 ? 1.0 : -1.0;
    float k = floor(f / 4.0);
    vec3 v = k < 0.5 ? vec3(0.0, s1 * P, s2 * Q) : k < 1.5 ? vec3(s1 * P, s2 * Q, 0.0) : vec3(s2 * Q, 0.0, s1 * P);
    float d = dot(n, v);
    if (d > d1) { d4 = d3; d3 = d2; d2 = d1; d1 = d; }
    else if (d > d2) { d4 = d3; d3 = d2; d2 = d; }
    else if (d > d3) { d4 = d3; d3 = d; }
    else if (d > d4) { d4 = d; }
  }
  float pent = smoothstep(0.345 - aa, 0.345 + aa, d1 - d2);
  float seam = band(d3 - d4, 0.018, aa) * (1.0 - pent);
  float edge = band(d1 - d2 - 0.345, 0.014, aa);
  vec3 col = mix(vec3(0.95), vec3(0.055), pent);
  return vec4(max(seam * 0.75, edge), col);
}

vec4 tennis(vec3 n, float aa) {
  float d = (n.z - 1.55 * n.x * n.y * (1.0 + 0.55 * n.z * n.z)) * 0.62;
  return vec4(-band(d, 0.034, aa), 0.80, 0.93, 0.16);
}

vec4 volleyball(vec3 n, float aa) {
  vec3 a = abs(n);
  float u; float m; float o;
  if (a.x > a.y && a.x > a.z) { u = n.y / a.x; m = a.x - max(a.y, a.z); o = 0.0; }
  else if (a.y > a.z) { u = n.z / a.y; m = a.y - max(a.x, a.z); o = 1.0; }
  else { u = n.x / a.z; m = a.z - max(a.x, a.y); o = 2.0; }
  u *= 1.0 - 0.10 * (1.0 - m);
  float seam = max(band(abs(u) - 0.33, 0.020, aa * 1.4), 1.0 - smoothstep(0.010, 0.010 + aa * 2.0, m));
  vec3 col = abs(u) < 0.33 ? vec3(0.97, 0.78, 0.10) : vec3(0.10, 0.27, 0.72);
  if (o > 1.5 && abs(u) >= 0.33) col = vec3(0.95);
  return vec4(seam, col);
}

vec4 running(vec3 n, float aa) {
  float lane = abs(fract(n.y * 3.5 + 0.5) - 0.5) / 3.5;
  return vec4(-(1.0 - smoothstep(0.014 - aa, 0.014 + aa, lane)), 0.80, 0.20, 0.13);
}

vec4 cycling(vec3 n, float aa) {
  float at = atan(n.z, n.x);
  float rim = length(n.xz);
  float spoke = abs(fract(at * 1.9098593 + 0.5) - 0.5) * rim / 1.9098593;
  return vec4(max(band(n.y, 0.03, aa), 1.0 - smoothstep(0.010 - aa, 0.010 + aa, spoke)), 0.06, 0.62, 0.60);
}

void main() {
  vec2 p = (FlutterFragCoord().xy - 0.5 * uSize) / (0.5 * min(uSize.x, uSize.y));
  float px = 2.0 / min(uSize.x, uSize.y);
  p /= 1.0 - px;
  float r2 = dot(p, p);
  if (r2 > 1.03) { fragColor = vec4(0.0); return; }
  float cover = 1.0 - smoothstep(1.0 - 2.2 * px, 1.0, sqrt(r2));
  float z = sqrt(max(0.0, 1.0 - r2));
  vec3 n = vec3(p.x, -p.y, z);
  vec3 m = turn(uTurn, n);
  float aa = min(0.05, 1.3 * px / max(z, 0.25));

  vec4 s = uSport < 0.5 ? basketball(m, aa) : uSport < 1.5 ? football(m, aa)
         : uSport < 2.5 ? tennis(m, aa) : uSport < 3.5 ? volleyball(m, aa)
         : uSport < 4.5 ? running(m, aa) : cycling(m, aa);
  vec3 base = s.yzw;

  // The skin: pebbles on a basketball, felt on a tennis ball.
  float fine = smoothstep(0.02, 0.006, px);
  vec3 g = vec3(0.0);
  float rough = 0.30;
  if (uSport < 0.5) {
    vec3 w = m * 88.0;
    g = vec3(cos(w.x) * sin(w.y) * sin(w.z), sin(w.x) * cos(w.y) * sin(w.z), sin(w.x) * sin(w.y) * cos(w.z)) * 0.30 * fine;
    base *= 0.94 + 0.06 * (sin(w.x) * sin(w.y) * sin(w.z)) * fine;
  } else if (uSport > 1.5 && uSport < 2.5) {
    vec3 w = m * 61.0;
    float f = fract(sin(dot(floor(w), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    base *= 0.90 + 0.13 * f * fine + 0.05 * (1.0 - fine);
    rough = 0.05;
  }
  if (s.x >= 0.0) base = mix(base, uSport > 0.5 && uSport < 1.5 ? vec3(0.30) : vec3(0.035), s.x * 0.94);
  else base = mix(base, vec3(0.96), -s.x);

  vec4 back = vec4(-uTurn.xyz, uTurn.w);
  vec3 nn = normalize(n + turn(back, g) * 0.55);
  vec3 key = normalize(vec3(-0.52, 0.78, 0.62));
  vec3 rim = normalize(vec3(0.85, -0.25, -0.35));
  float dif = max(dot(nn, key), 0.0);
  float wrap = max(dot(n, key) * 0.5 + 0.5, 0.0);
  float spec = pow(max(dot(nn, normalize(key + vec3(0.0, 0.0, 1.0))), 0.0), 38.0) * rough;
  float fres = pow(1.0 - z, 3.0);
  base *= base;
  vec3 col = base * (0.045 + 0.16 * wrap * wrap + 1.28 * dif) + vec3(spec);
  col += (base * 0.7 + 0.05) * fres * max(dot(n, rim) + 0.55, 0.0) * 0.9;
  col = sqrt(clamp(col, 0.0, 1.0));
  col = mix(col, vec3(dot(col, vec3(0.299, 0.587, 0.114))), uGrey);
  fragColor = vec4(col, 1.0) * cover;
}
