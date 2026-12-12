#include <flutter/runtime_effect.glsl>

// Organic liquid-water caustic shimmer for loading skeletons.
// Multi-harmonic sine/cosine ripples bend the sweeping light crest so it flows
// like sunlight over gentle water rather than a rigid straight beam.
uniform vec4 uBounds;     // (left, top, width, height) in logical px
uniform float uPhase;     // 0..1 repeating cycle
uniform vec4 uBase;       // straight RGBA base bone color
uniform vec4 uHighlight;  // straight RGBA luminous water-crest color
out vec4 fragColor;

void main() {
  vec2 size = max(uBounds.zw, vec2(1.0));
  vec2 uv = (FlutterFragCoord().xy - uBounds.xy) / size;
  float aspect = clamp(size.x / size.y, 0.45, 2.8);
  vec2 p = vec2(uv.x * aspect, uv.y);

  const float tau = 6.2831853;
  float phaseAngle = uPhase * tau;

  // Layered organic water ripples bending the wavefront smoothly.
  float ripple1 = sin(p.y * 5.0 - phaseAngle) * 0.115;
  float ripple2 = sin(p.y * 10.6 + p.x * 2.5 + phaseAngle * 2.0) * 0.048;
  float ripple3 = cos(p.y * 3.2 - p.x * 3.6 + phaseAngle) * 0.068;
  float fluidOffset = ripple1 + ripple2 + ripple3;

  // Smooth sine-eased horizontal flow with primary crest + trailing water wake.
  float travel = 0.5 - 0.5 * cos(uPhase * 3.14159265);
  float sweep = mix(-0.48, aspect + 0.48, travel);
  float d1 = (p.x + p.y * 0.18 + fluidOffset) - sweep;
  float crest1 = exp(-d1 * d1 * 7.2);

  float wakeWave = sin(p.y * 7.2 - phaseAngle) * 0.055;
  float d2 = d1 + 0.34 - wakeWave;
  float crest2 = exp(-d2 * d2 * 13.5) * 0.44;

  // Gentle surface caustic shimmer modulation.
  float caustic = 0.86 + 0.14 * sin(p.x * 5.8 - p.y * 4.8 - phaseAngle);
  float glow = clamp((crest1 + crest2) * caustic, 0.0, 1.0);

  vec4 color = mix(uBase, uHighlight, glow);
  fragColor = vec4(color.rgb * color.a, color.a);
}
