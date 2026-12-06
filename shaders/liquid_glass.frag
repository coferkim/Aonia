#include <flutter/runtime_effect.glsl>

uniform vec2 uLens;
uniform vec2 uBar;
uniform vec2 uOrigin;
uniform float uPad;
uniform float uDark;
uniform float uRail;
uniform float uCorner;
uniform float uSurface;
uniform sampler2D uScene;
out vec4 fragColor;

vec3 scene(vec2 pixel) {
  vec2 texel = .5 / (uBar + 2.0 * uPad);
  vec2 uv = clamp((pixel + uPad) / (uBar + 2.0 * uPad), texel, 1.0 - texel);
  vec4 sampleColor = texture(uScene, uv);
  return sampleColor.rgb + (1.0 - sampleColor.a) * mix(vec3(.965), vec3(.09), uDark);
}

void main() {
  vec2 point = FlutterFragCoord().xy;
  vec2 halfSize = .5 * uLens;
  float radius = min(uCorner, min(halfSize.x, halfSize.y));
  vec2 local = point - halfSize;
  vec2 spine = clamp(local, -(halfSize - radius), halfSize - radius);
  vec2 edge = (local - spine) / max(radius, 1.0);
  float depth = clamp(dot(edge, edge), 0.0, 1.0);
  float rim = smoothstep(.32, .98, depth);
  vec3 normal = normalize(vec3(edge, sqrt(max(.028, 1.0 - depth))));
  vec3 ray = refract(vec3(0.0, 0.0, -1.0), normal, 1.0 / 1.42);
  vec2 bend = mix(13.0, 9.0, uRail) * ray.xy / max(.35, -ray.z);
  vec2 at = uOrigin + point + bend;
  vec3 light = scene(at);
  vec3 tint = mix(vec3(.96, .975, 1.0), vec3(.095, .11, .135), uDark);
  vec3 glass = mix(light, tint, mix(.115, .055, uRail) + .035 * uDark);
  float reflection = pow(max(0.0, dot(normal, normalize(vec3(-.48, -.73, .48)))), 10.0);
  glass = mix(glass, vec3(1.0), (.21 * reflection + .065 * rim) * mix(1.0, .64, uRail));
  float alpha = mix(.13 + .47 * smoothstep(.38, .94, depth), .08 + .42 * rim, uRail);
  if (uSurface > .5) {
    vec2 wall = abs(local) - (halfSize - radius);
    float distanceIn = radius - length(max(wall, 0.0)) - min(max(wall.x, wall.y), 0.0);
    float shoulder = 1.0 - smoothstep(0.0, mix(8.0, 13.0, clamp(uSurface - 1.0, 0.0, 1.0)), distanceIn);
    vec2 direction = length(max(wall, 0.0)) > .001
        ? normalize(max(wall, 0.0)) * sign(local)
        : (wall.x > wall.y ? vec2(sign(local.x), 0.0) : vec2(0.0, sign(local.y)));
    vec3 surfaceNormal = normalize(vec3(direction * shoulder, 1.0 - .63 * shoulder));
    vec3 surfaceRay = refract(vec3(0., 0., -1.), surfaceNormal, 1.0 / 1.42);
    vec2 refracted = uOrigin + point + 11.0 * surfaceRay.xy / max(.48, -surfaceRay.z);
    vec3 edgeColor = .5 * scene(refracted) + .25 * scene(refracted + direction * 1.6) + .25 * scene(refracted - direction * 1.6);
    bool widePane = uSurface > 1.5 && uSurface < 2.5 && uLens.y > 260.0;
    if (widePane) {
      vec2 tangent = vec2(-direction.y, direction.x);
      edgeColor = .24 * edgeColor + .19 * (
        scene(refracted + tangent * 5.0) + scene(refracted - tangent * 5.0) +
        scene(refracted + direction * 4.0) + scene(refracted - direction * 4.0)
      );
    }
    float glint = pow(max(0.0, dot(surfaceNormal, normalize(vec3(-.46, -.67, .58)))), 6.0);
    glass = mix(mix(edgeColor, tint, widePane ? .38 : .12), vec3(1.0), .36 * glint);
    alpha = shoulder * ((widePane ? .31 : .43) + .19 * glint);
    if (uSurface > 2.5) {
      alpha *= .26 * smoothstep(0.0, 3.0, distanceIn);
    }
  }
  fragColor = vec4(glass * alpha, alpha);
}
