#include <flutter/runtime_effect.glsl>

uniform vec2 uLens;
uniform vec2 uBar;
uniform vec2 uOrigin;
uniform float uPad;
uniform float uDark;
uniform float uRail;
uniform float uCorner;
uniform float uSurface;
uniform float uFlatBottom;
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
  bool flatBottom = uFlatBottom > 0.5;
  float radius = flatBottom
      ? min(uCorner, min(halfSize.x, uLens.y))
      : min(uCorner, min(halfSize.x, halfSize.y));
  vec2 local = point - halfSize;
  vec2 wall = vec2(
    abs(local.x) - (halfSize.x - radius),
    (flatBottom ? -local.y : abs(local.y)) - (halfSize.y - radius)
  );
  vec2 q = max(wall, 0.0);
  float qLen = length(q);
  float signedDist = qLen + min(max(wall.x, wall.y), 0.0) - radius;
  float distIn = max(0.0, -signedDist);

  // Outward surface direction (smooth around rounded caps, exact on flat edges).
  vec2 dir;
  if (qLen > 1e-4) {
    dir = (q / qLen) * vec2(
      local.x >= 0.0 ? 1.0 : -1.0,
      (flatBottom || local.y < 0.0) ? -1.0 : 1.0
    );
  } else if (wall.x > wall.y) {
    dir = vec2(local.x >= 0.0 ? 1.0 : -1.0, 0.0);
  } else {
    dir = vec2(0.0, (flatBottom || local.y < 0.0) ? -1.0 : 1.0);
  }

  // Real convex liquid-glass bezel optics:
  //   bezel curvature = 22px, refraction strength = 1.15,
  //   center magnification = 0.03 (1.03x), spectral dispersion = 0.45.
  const float kRefractionStrength = 1.15;
  const float kBezelWidth = 22.0;
  const float kCenterZoom = 0.03;
  const float kDispersion = 0.45;

  float bezel = min(kBezelWidth, min(halfSize.x, halfSize.y));
  float edgeT = clamp(1.0 - distIn / max(bezel, 1.0), 0.0, 1.0);
  // Quartic squircle dome profile: C2-smooth flat center blending into a steep glass bevel.
  float t2 = edgeT * edgeT;
  float t4 = t2 * t2;
  float dome = sqrt(max(1e-4, 1.0 - t4));
  float slope = 2.0 * edgeT * t2 / max(0.32, dome);
  vec3 normal = normalize(vec3(dir * slope * 0.72, 1.0));
  vec3 ray = refract(vec3(0.0, 0.0, -1.0), normal, 1.0 / 1.48);
  vec2 bend = bezel * kRefractionStrength * ray.xy / max(0.28, -ray.z);

  // Gentle 1.03x optical magnification anchored at the capsule center.
  vec2 sampleBase = uOrigin + halfSize + local / (1.0 + kCenterZoom);

  // 5-band continuous spectral dispersion along the real refracted ray.
  // Neutral/flat backgrounds remain completely colorless; high-contrast edges disperse naturally.
  float disp = kDispersion * smoothstep(0.08, 0.98, edgeT);
  vec3 sR = scene(sampleBase + bend * (1.0 - disp));
  vec3 sY = scene(sampleBase + bend * (1.0 - disp * 0.5));
  vec3 sG = scene(sampleBase + bend);
  vec3 sB = scene(sampleBase + bend * (1.0 + disp * 0.5));
  vec3 sV = scene(sampleBase + bend * (1.0 + disp));
  vec3 light = vec3(
    sR.r * 0.62 + sY.r * 0.38,
    sY.g * 0.25 + sG.g * 0.50 + sB.g * 0.25,
    sB.b * 0.38 + sV.b * 0.62
  );

  // Crystal-clear optical glass body with deep obsidian tint in dark mode.
  vec3 tint = mix(vec3(.97, .985, 1.0), vec3(.085, .10, .135), uDark);
  vec3 glass = mix(light, tint, mix(.04, .02, uRail) + mix(.13, .16, uRail) * uDark);

  // Physical Fresnel reflection + dual-lobe specular catchlight (no fake angle-based rainbow).
  float fresnel = pow(max(0.0, 1.0 - max(0.0, normal.z)), 2.6);
  float primaryHalo = pow(max(0.0, dot(normal, normalize(vec3(-.42, -.78, .46)))), 14.0);
  float bounceHalo = pow(max(0.0, dot(normal, normalize(vec3(.40, .74, .54)))), 12.0);
  // Subtle curved-wall thickness shading just inside the grazing lip for lens volume.
  float lipDepth = smoothstep(0.55, 1.0, edgeT) * (1.0 - smoothstep(0.88, 1.0, edgeT));
  glass = mix(glass, mix(vec3(.12, .16, .22), vec3(0.0), uDark), lipDepth * mix(.055, .12, uDark));
  float haloStrength = (.42 * primaryHalo + .18 * bounceHalo + .24 * fresnel) * mix(1.0, .86, uRail);
  glass = mix(glass, vec3(1.0), clamp(haloStrength, 0.0, .78));

  float alpha = mix(.88 + .11 * fresnel, .82 + .16 * fresnel, uRail);

  if (uSurface > .5) {
    float bandWidth = uSurface > 2.5 ? 22.0 : mix(8.0, 13.0, clamp(uSurface - 1.0, 0.0, 1.0));
    float shoulder = 1.0 - smoothstep(0.0, bandWidth, distIn);
    vec3 surfaceNormal = normalize(vec3(dir * shoulder, 1.0 - .64 * shoulder));
    vec3 surfaceRay = refract(vec3(0., 0., -1.), surfaceNormal, 1.0 / 1.44);
    vec2 refractedOffset = (uSurface > 2.5 ? 16.0 : 11.0) * surfaceRay.xy / max(.44, -surfaceRay.z);
    vec2 refracted = uOrigin + point + refractedOffset;

    // Chromatic dispersion along glass panel / floating window bezel.
    float rimDisp = uSurface > 2.5 ? .045 * shoulder : .12 * shoulder;
    vec3 edgeColor = vec3(
      scene(uOrigin + point + refractedOffset * (1.0 - rimDisp)).r,
      scene(refracted).g,
      scene(uOrigin + point + refractedOffset * (1.0 + rimDisp)).b
    );
    edgeColor = .55 * edgeColor + .225 * scene(refracted + dir * 1.6) + .225 * scene(refracted - dir * 1.6);

    bool widePane = uSurface > 1.5 && uSurface < 2.5 && uLens.y > 260.0;
    if (widePane) {
      vec2 tangent = vec2(-dir.y, dir.x);
      edgeColor = .24 * edgeColor + .19 * (
        scene(refracted + tangent * 5.0) + scene(refracted - tangent * 5.0) +
        scene(refracted + dir * 4.0) + scene(refracted - dir * 4.0)
      );
    }
    float glint = pow(max(0.0, dot(surfaceNormal, normalize(vec3(-.46, -.67, .58)))), 7.0);
    glass = mix(edgeColor, tint, widePane ? .38 : (uSurface > 2.5 ? .035 : .12));
    glass = mix(glass, vec3(1.0), (uSurface > 2.5 ? .16 : .36) * glint);
    alpha = shoulder * ((widePane ? .31 : (uSurface > 2.5 ? .36 : .43)) + .10 * glint);
    if (uSurface > 2.5) {
      alpha *= smoothstep(0.0, 2.0, distIn);
    }
  }
  fragColor = vec4(glass * alpha, alpha);
}
