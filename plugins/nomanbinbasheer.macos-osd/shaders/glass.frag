#version 440
// One Liquid Glass capsule in one draw: the tint, the soft light that gathers
// inside its edge, the shadow around it, and the rim, bright where the edge faces up or down and
// fading to a thin dark line at the two ends. Hyprland blurs what is behind.
// Rebuild: qsb --qt6 -o glass.frag.qsb glass.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float radius;
  float rim;
  float glow;
  float contour;
  float shadow;
  float margin;
  vec2 size;
  vec4 tint;
};

const float POWER = 2.2;

float shape(vec2 p) {
  vec2 q = abs(p - size * 0.5) - (size * 0.5 - radius);
  if (q.x > 0.0 && q.y > 0.0) return pow(pow(q.x, POWER) + pow(q.y, POWER), 1.0 / POWER) - radius;
  return max(q.x, q.y) - radius;
}

vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }

void main() {
  vec2 p = qt_TexCoord0 * (size + 2.0 * margin) - margin;
  float px = max(abs(dFdx(p.x)), 0.0001);
  float d = shape(p);
  vec2 g = vec2(shape(p + vec2(0.25, 0.0)) - shape(p - vec2(0.25, 0.0)),
                shape(p + vec2(0.0, 0.25)) - shape(p - vec2(0.0, 0.25))) * 2.0;
  float slope = max(length(g), 0.0001);
  d /= slope;
  float facing = abs(g.y / slope);
  float down = p.y / size.y;

  vec4 c = tint;

  // Light gathered in the bevel, a little stronger along the top.
  float bevel = exp(d / 5.0) * mix(1.0, 0.65, down) * glow;
  c = over(vec4(vec3(bevel), bevel), c);

  // The rim itself, just over a pixel wide.
  float width = max(1.1, 1.25 * px);
  float line = clamp((d + width) / px + 0.5, 0.0, 1.0);
  float lit = line * rim * mix(0.10, mix(0.86, 1.0, down), pow(facing, 2.2));
  c = over(vec4(vec3(lit), lit), c);
  float dark = line * contour * pow(1.0 - facing, 1.5);
  c = over(vec4(vec3(0.0), dark), c);

  // Outside only, so the glass stays clear. Kept under the 0.12 alpha where
  // Hyprland starts to blur this layer, or it would frost a halo around it.
  float inside = clamp(0.5 - d / px, 0.0, 1.0);
  float away = max(shape(p - vec2(0.0, 5.0)), 0.0) / 11.0;
  float shade = shadow * exp(-away * away) * smoothstep(margin, margin * 0.6, d);
  fragColor = (c * inside + vec4(vec3(0.0), shade) * (1.0 - inside)) * qt_Opacity;
}
