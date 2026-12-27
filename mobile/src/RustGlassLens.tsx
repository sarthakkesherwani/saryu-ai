import { Canvas, Fill, Shader, Skia } from '@shopify/react-native-skia';
import { useState } from 'react';
import { StyleSheet, View, type LayoutChangeEvent } from 'react-native';
import { clearGlass as glass } from './rustGlassMaterial';

// Mobile adaptation of the Rust Glass squircle, bevel, lens and rim equations.
// Native glass supplies the backdrop. This shader draws the clear optical surface.
const effect = Skia.RuntimeEffect.Make(`
uniform float2 size;
uniform float2 touch;
uniform float pressed;
uniform float cornerRadius;
float3 squircle(float2 p, float2 halfSize, float2 radius, float n) {
  float2 r = max(min(radius, halfSize), float2(0.001));
  float2 s = float2(p.x >= 0.0 ? 1.0 : -1.0, p.y >= 0.0 ? 1.0 : -1.0);
  float2 q = abs(p) - (halfSize - r);
  if (q.x > 0.0 && q.y > 0.0) {
    float2 u = q / r;
    float l = pow(pow(u.x, n) + pow(u.y, n), 1.0 / n);
    float2 g = float2(pow(u.x, n - 1.0), pow(u.y, n - 1.0)) * pow(l, 1.0 - n) / r;
    float gl = max(length(g), 0.00001);
    return float3((l - 1.0) / gl, s * g / gl);
  }
  float2 e = q - r;
  return e.x > e.y ? float3(e.x, s.x, 0.0) : float3(e.y, 0.0, s.y);
}
float bevel(float t) {
  float u = 1.0 - clamp(t, 0.0, 1.0);
  return 1.0 - sqrt(max(1.0 - u * u, 0.0));
}
float gauss(float x) { return exp(-x * x); }
half4 main(float2 p) {
  float2 halfSize = max(size * 0.5 - float2(0.8), float2(1.0));
  float radius = min(min(halfSize.x, halfSize.y), cornerRadius * 1.08);
  float3 f = squircle(p - size * 0.5, halfSize, float2(radius), 2.18);
  float cov = 1.0 - smoothstep(-0.72, 0.72, f.x);
  float depth = max(-f.x, 0.0);
  float shift = ${glass.outer_refraction.toFixed(1)} * bevel(depth / ${glass.outer_depth.toFixed(1)})
    - ${glass.refraction.toFixed(1)} * bevel(depth / ${glass.depth.toFixed(1)});
  float facing = dot(f.yz, float2(-0.35, -0.94));
  float nearLight = max(facing, 0.0);
  float farLight = max(-facing, 0.0);
  float rw = max(${glass.rim_width.toFixed(2)}, 0.9);
  float line = gauss((depth - rw * 0.55) / (rw * 0.68));
  float soft = exp(-depth / (rw * 3.2));
  float profile = 0.55 * line + 0.45 * soft;
  float dir = (1.0 - 0.9 * ${glass.dark_edge.toFixed(2)}) * pow(nearLight, 1.6) + pow(farLight, 1.2);
  float key = ${glass.rim_base.toFixed(2)} + (1.0 - ${glass.rim_base.toFixed(2)}) * min(dir, 1.0);
  float rim = clamp(${glass.rim.toFixed(2)} * key * profile, 0.0, 1.0);
  float shade = ${glass.inner_shadow.toFixed(2)} * nearLight * (1.0 - smoothstep(0.0, 12.0, depth));
  float glow = ${glass.inner_glow.toFixed(2)} * farLight * exp(-depth / 3.0);
  float2 q = (p - touch) / 32.0;
  float touchLight = pressed * exp(-dot(q, q) * 1.6) * (0.12 + abs(shift) * 0.002);
  float light = clamp(rim + glow + touchLight + 0.025, 0.0, 1.0);
  float edge = gauss(max(depth - 0.18, 0.0) / 0.65);
  float dark = clamp(shade + ${glass.dark_edge.toFixed(2)} * edge * (0.35 + 0.65 * nearLight), 0.0, 1.0);
  float combined = light + dark * (1.0 - light);
  float alpha = combined * cov;
  float value = light / max(combined, 0.001);
  return half4(half3(value * alpha), half(alpha));
}
`);

export function RustGlassLens({ touch, pressed = false, radius = 18 }: {
  touch?: { x: number; y: number };
  pressed?: boolean;
  radius?: number;
}) {
  const [size, setSize] = useState({ width: 0, height: 0 });
  const onLayout = (event: LayoutChangeEvent) => {
    const { width, height } = event.nativeEvent.layout;
    setSize((old) => old.width === width && old.height === height ? old : { width, height });
  };
  return (
    <View pointerEvents="none" style={StyleSheet.absoluteFill} onLayout={onLayout}>
      {effect && size.width > 0 && size.height > 0 ? (
        <Canvas style={StyleSheet.absoluteFill}>
          <Fill>
            <Shader source={effect} uniforms={{
              size: [size.width, size.height],
              touch: [touch?.x ?? size.width / 2, touch?.y ?? size.height / 2],
              pressed: pressed ? 1 : 0,
              cornerRadius: radius,
            }} />
          </Fill>
        </Canvas>
      ) : null}
    </View>
  );
}
