#version 440
// One window in one draw: its picture, the title bar above it, and the corners
// Hyprland gives it (rounding_power 3), smooth at any size.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float radius;
  float bar;
  float power;
  vec2 size;
  vec4 barColor;
  vec4 backing;
  vec4 line;
};
layout(binding = 1) uniform sampler2D source;
void main() {
  vec2 p = qt_TexCoord0 * size;
  float px = max(length(vec2(dFdx(p.x), dFdy(p.x))), 0.0001);
  vec2 q = abs(p - size * 0.5) - (size * 0.5 - radius);
  float d = q.x > 0.0 && q.y > 0.0 ? pow(pow(q.x, power) + pow(q.y, power), 1.0 / power) - radius : max(q.x, q.y) - radius;
  vec2 uv = vec2(p.x / size.x, (p.y - bar) / max(1.0, size.y - bar));
  vec4 c = texture(source, uv);
  c += backing * (1.0 - c.a);
  if (bar > 0.0) c = mix(barColor, c, clamp((p.y - bar) / px + 0.5, 0.0, 1.0));
  // A hairline, as wide as a pixel whatever the size.
  float edge = clamp(1.0 + (d + 0.5 * px) / px, 0.0, 1.0);
  c = mix(c, vec4(line.rgb + c.rgb * (1.0 - line.a), max(c.a, line.a)), edge);
  fragColor = c * clamp(0.5 - d / px, 0.0, 1.0) * qt_Opacity;
}
