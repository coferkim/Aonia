#include <flutter/runtime_effect.glsl>

// Weightless, airy macOS Genie ("神奇效果") funnel warp shader.
// - Opening (uDirection = 0): runs continuously from q = 0.0 all the way to
//   q = 1.0 so the popup expands seamlessly out of the dock until 100% open.
// - Closing (uDirection = 1): after controls retract, curves into a silk-light
//   funnel and pours smoothly into the narrow center spout at the bottom dock.
// Single-return main() guarantees clean HLSL/ANGLE compilation on Windows.
uniform vec4 uSource;     // (left, top, right, bottom) of card in canvas logical px
uniform vec4 uTarget;     // (left, top, right, bottom) of narrow funnel mouth at dock
uniform float uProgress;  // 0 = full open card, 1 = fully tucked into dock funnel
uniform float uDirection; // 1 = closing into dock, 0 = opening out of dock
uniform sampler2D uCard;
out vec4 fragColor;

float easeOutCubic(float t) {
  float r = 1.0 - clamp(t, 0.0, 1.0);
  return 1.0 - r * r * r;
}

float easeOutQuart(float t) {
  float r = 1.0 - clamp(t, 0.0, 1.0);
  float r2 = r * r;
  return 1.0 - r2 * r2;
}

float easeInOutSine(float t) {
  float x = clamp(t, 0.0, 1.0);
  return 0.5 - 0.5 * cos(3.14159265 * x);
}

void main() {
  vec2 point = FlutterFragCoord().xy;
  float p = clamp(uProgress, 0.0, 1.0);
  float q = 1.0 - p; // 0 = in dock, 1 = full open card
  float closing = step(0.5, uDirection);

  // Closing (p: 0 -> 1): Aladdin's lamp convergence — gather smoothly into a
  // graceful narrow neck, pour straight into the emerging MiniPlayer pill, and
  // stay luminous right into the pill center before dissolving at the tail.
  float pinchClose = easeOutCubic(p / 0.42);
  float botClose = easeInOutSine((p - 0.02) / 0.64);
  float topClose = easeInOutSine((p - 0.14) / 0.86);
  float fadeClose = mix(1.0, 0.92, pinchClose) * (1.0 - smoothstep(0.86, 1.0, p));

  // Opening (q: 0 -> 1): nimble, buoyant macOS Genie launch with airy lift!
  // - Immediate upward spring launch (easeOutQuart) out of the center dock spout
  // - Bottom trails organically so the card flows gracefully through the S-funnel
  // - Curved waist holds during the upward leap, then unfurls with a delicate
  //   ~2% elastic micro-bloom that settles weightlessly at q = 1.0.
  float topOpen = 1.0 - easeOutQuart(q / 0.66);
  float botOpen = 1.0 - easeOutCubic((q - 0.08) / 0.72);
  float unfurlT = clamp((q - 0.30) / 0.70, 0.0, 1.0);
  // Subtle damped overshoot bloom (~2.2% at q ~ 0.80) for organic flexibility.
  float elasticBloom = sin(3.14159265 * pow(unfurlT, 0.85)) * (1.0 - unfurlT) * 0.065;
  float pinchOpen = (1.0 - easeOutCubic(unfurlT)) - elasticBloom;
  float fadeOpen = smoothstep(0.0, 0.14, q) * mix(0.88, 1.0, easeOutCubic(q));

  float pinch = mix(pinchOpen, pinchClose, closing);
  float slideBot = mix(botOpen, botClose, closing);
  float slideTop = mix(topOpen, topClose, closing);
  float airyFade = mix(fadeOpen, fadeClose, closing) * step(p, 0.998);

  float topY = mix(uSource.y, uTarget.w, slideTop);
  float botY = mix(uSource.w, uTarget.w, slideBot);
  float cardH = max(1.0, botY - topY);

  // Graceful cosine S-curve defining the funnel walls from card top to dock mouth.
  float chuteSpan = max(1.0, uTarget.w - uSource.y);
  float fy = clamp((point.y - uSource.y) / chuteSpan, 0.0, 1.0);
  float funnelCurve = 0.5 - 0.5 * cos(3.14159265 * fy);

  float leftX = mix(uSource.x, mix(uSource.x, uTarget.x, funnelCurve), pinch);
  float rightX = mix(uSource.z, mix(uSource.z, uTarget.z, funnelCurve), pinch);
  float cardW = max(1.0, rightX - leftX);

  float u = (point.x - leftX) / cardW;
  float v = (point.y - topY) / cardH;

  // Pixel-accurate anti-aliasing on all four curved/sliding boundaries.
  float dxEdge = min(point.x - leftX, rightX - point.x);
  float dyEdge = min(point.y - topY, botY - point.y);
  float edgeAA = smoothstep(-0.85, 0.85, dxEdge) * smoothstep(-0.85, 0.85, dyEdge);

  vec2 uv = clamp(vec2(u, v), vec2(0.001), vec2(0.999));
  vec4 sampleColor = texture(uCard, uv);

  // Ethereal liquid-glass rim highlight along the curving silk walls + subtle
  // Aladdin's lamp convergence glow right where the stream pours into the dock.
  float wallGlow = smoothstep(16.0, 0.0, dxEdge) * max(0.0, pinch) * airyFade;
  float mouthGlow = smoothstep(46.0, 0.0, abs(uTarget.w - point.y)) * max(0.0, pinch) * closing * airyFade;
  vec3 litRgb = sampleColor.rgb + vec3((0.11 * wallGlow + 0.14 * mouthGlow) * sampleColor.a);

  float mask = edgeAA * airyFade;
  fragColor = vec4(litRgb * mask, sampleColor.a * mask);
}
