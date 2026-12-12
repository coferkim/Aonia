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
  float rim = smoothstep(.24, .98, depth);
  vec3 normal = normalize(vec3(edge, sqrt(max(.024, 1.0 - depth))));
  vec3 ray = refract(vec3(0.0, 0.0, -1.0), normal, 1.0 / 1.44);

  // Stronger optical edge refraction on both the navigation rail and active lens.
  vec2 bend = mix(15.0, 11.5, uRail) * ray.xy / max(.34, -ray.z);

  // Prismatic RGB dispersion (chromatic aberration) along the curved bezel.
  float dispersion = mix(.17, .24, uRail) * smoothstep(.22, .96, depth);
  vec2 atR = uOrigin + point + bend * (1.0 - dispersion);
  vec2 atG = uOrigin + point + bend;
  vec2 atB = uOrigin + point + bend * (1.0 + dispersion);
  vec3 light = vec3(scene(atR).r, scene(atG).g, scene(atB).b);

  // Remove milky white veil on narrow-screen nav bar: crystal-clear tint in light mode,
  // deep translucent obsidian glass in dark mode.
  vec3 tint = mix(vec3(.97, .985, 1.0), vec3(.085, .10, .135), uDark);
  vec3 glass = mix(light, tint, mix(.055, .025, uRail) + mix(.13, .16, uRail) * uDark);

  // Spectral prismatic iridescence along grazing incidence bevel angles.
  float spectralBand = smoothstep(.52, .98, depth) * (1.0 - .35 * uDark);
  float angle = atan(edge.y, edge.x);
  vec3 prism = 0.5 + 0.5 * cos(angle * 2.0 + vec3(0.0, 2.094, 4.188));
  glass = mix(glass, mix(glass, prism, .36), spectralBand * mix(.22, .32, uRail));

  // Dual-lobe specular halo (top-left catchlight + bottom-right caustic bounce + Fresnel glow).
  float primaryHalo = pow(max(0.0, dot(normal, normalize(vec3(-.44, -.76, .48)))), 7.0);
  float bounceHalo = pow(max(0.0, dot(normal, normalize(vec3(.38, .72, .56)))), 9.0);
  float fresnelGlow = pow(rim, 1.9);
  float haloStrength = (.34 * primaryHalo + .16 * bounceHalo + .18 * fresnelGlow) * mix(1.0, .92, uRail);
  glass = mix(glass, vec3(1.0), clamp(haloStrength, 0.0, .72));

  // High transmission alpha since `light` already carries the real refracted scene.
  float alpha = mix(.82 + .17 * rim, .76 + .22 * rim, uRail);

  if (uSurface > .5) {
    vec2 wall = abs(local) - (halfSize - radius);
    float distanceIn = radius - length(max(wall, 0.0)) - min(max(wall.x, wall.y), 0.0);
    bool isWindow = uSurface > 2.5;
    float bandWidth = isWindow ? 14.0 : mix(8.0, 13.0, clamp(uSurface - 1.0, 0.0, 1.0));
    float shoulder = 1.0 - smoothstep(0.0, bandWidth, distanceIn);
    vec2 direction = length(max(wall, 0.0)) > .001
        ? normalize(max(wall, 0.0)) * sign(local)
        : (wall.x > wall.y ? vec2(sign(local.x), 0.0) : vec2(0.0, sign(local.y)));
    vec3 surfaceNormal = normalize(vec3(direction * shoulder, 1.0 - .64 * shoulder));
    vec3 surfaceRay = refract(vec3(0., 0., -1.), surfaceNormal, 1.0 / 1.44);
    vec2 refractedOffset = (isWindow ? 14.0 : 11.0) * surfaceRay.xy / max(.44, -surfaceRay.z);
    vec2 refracted = uOrigin + point + refractedOffset;

    if (isWindow) {
      // Crystal-clear water-droplet Liquid Glass lens over the live captured
      // desktop backdrop:
      // - Razor-sharp, zero-blur transparent center (no milky veil)
      // - Bold quarter-circle convex glass dome along the outer bezel
      // - True physical Snell's Law RGB dispersion (iorR=1.44, G=1.52, B=1.62)
      // - Delicate outer refractive contour + crisp internal specular gleam
      float bezelWidth = min(28.0, min(halfSize.x, halfSize.y) * .56);
      float t = clamp(1.0 - distanceIn / max(bezelWidth, 1.0), 0.0, 1.0);
      // Smooth superellipse dome slope: completely flat in center, steep
      // spherical lens curvature near the outer glass rim.
      float dome = pow(t, 1.45);
      vec3 lensNormal = normalize(vec3(
        direction * dome,
        sqrt(max(.018, 1.0 - min(.982, dome * dome)))
      ));

      vec3 rayR = refract(vec3(0.0, 0.0, -1.0), lensNormal, 1.0 / 1.44);
      vec3 rayG = refract(vec3(0.0, 0.0, -1.0), lensNormal, 1.0 / 1.52);
      vec3 rayB = refract(vec3(0.0, 0.0, -1.0), lensNormal, 1.0 / 1.62);

      // Strong convex lens displacement pulling background pixels around rim.
      float bendScale = 34.0 * smoothstep(0.0, .14, t);
      vec2 bendR = bendScale * rayR.xy / max(.22, -rayR.z);
      vec2 bendG = bendScale * rayG.xy / max(.22, -rayG.z);
      vec2 bendB = bendScale * rayB.xy / max(.22, -rayB.z);

      vec2 basePos = uOrigin + point;
      vec3 refractedScene = vec3(
        scene(basePos + bendR).r,
        scene(basePos + bendG).g,
        scene(basePos + bendB).b
      );

      // Keep light mode crystal-clear (pure water/glass); subtle smoked tint in dark mode.
      glass = mix(refractedScene, vec3(.07, .085, .12), uDark * .16);

      // Crisp specular highlight on curved dome + delicate outer contact edge
      // so the droplet silhouette reads cleanly even over pure white.
      float topSpec = pow(max(0.0, dot(lensNormal, normalize(vec3(-.38, -.82, .42)))), 12.0);
      float botSpec = pow(max(0.0, dot(lensNormal, normalize(vec3(.32, .78, .54)))), 10.0);
      float fresnel = pow(t, 3.0);
      float outerContour = smoothstep(.86, 1.0, t) * (1.0 - .55 * uDark);

      glass = mix(glass, vec3(1.0), clamp(.55 * topSpec + .28 * botSpec + .18 * fresnel, 0.0, .82));
      glass *= 1.0 - .14 * outerContour;

      // Seamless transition: flat center (t == 0) passes straight through
      // Windows DWM at 100% native pixel sharpness and native refresh rate
      // (zero blur, zero lag), while the 28px curved glass bezel renders full
      // 1:1 Snell refraction + RGB prism dispersion.
      float bezelAlpha = smoothstep(0.0, .12, t);
      if (uDark > .5) {
        vec3 darkCenter = vec3(.07, .085, .12);
        glass = mix(darkCenter, glass, bezelAlpha);
        alpha = mix(.16, 1.0, bezelAlpha);
      } else {
        alpha = bezelAlpha;
      }
    } else {
      // Chromatic dispersion along in-app glass panel bezel.
      float rimDisp = .12 * shoulder;
      vec3 edgeColor = vec3(
        scene(uOrigin + point + refractedOffset * (1.0 - rimDisp)).r,
        scene(refracted).g,
        scene(uOrigin + point + refractedOffset * (1.0 + rimDisp)).b
      );
      edgeColor = .55 * edgeColor + .225 * scene(refracted + direction * 1.6) + .225 * scene(refracted - direction * 1.6);

      bool widePane = uSurface > 1.5 && uSurface < 2.5 && uLens.y > 260.0;
      if (widePane) {
        vec2 tangent = vec2(-direction.y, direction.x);
        edgeColor = .24 * edgeColor + .19 * (
          scene(refracted + tangent * 5.0) + scene(refracted - tangent * 5.0) +
          scene(refracted + direction * 4.0) + scene(refracted - direction * 4.0)
        );
      }
      float glint = pow(max(0.0, dot(surfaceNormal, normalize(vec3(-.46, -.67, .58)))), 7.0);
      glass = mix(edgeColor, tint, widePane ? .38 : .12);
      glass = mix(glass, vec3(1.0), .36 * glint);
      alpha = shoulder * ((widePane ? .31 : .43) + .10 * glint);
    }
  }
  fragColor = vec4(glass * alpha, alpha);
}
