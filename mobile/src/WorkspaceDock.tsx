import { Feather } from '@expo/vector-icons';
import { Canvas, Fill, Shader, Skia } from '@shopify/react-native-skia';
import { useEffect, useMemo, useRef } from 'react';
import { Animated, PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { GlassSurface } from './Glass';
import { regularGlass as glass } from './rustGlassMaterial';

export type Workspace = 'Study' | 'Code';
const CELL = 104;
const WIDTH = CELL * 2 + 8;
const HEIGHT = 46;

// Port of Rust Glass's signed-distance, bevel and rim calculations to SkSL.
// The mobile thumb uses a local blue backdrop because native views cannot be sampled here.
const lens = Skia.RuntimeEffect.Make(`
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
float3 backdrop(float2 p) {
  float t = clamp(p.y / 46.0, 0.0, 1.0);
  return mix(float3(0.90, 0.97, 1.0), float3(0.65, 0.83, 0.97), t);
}
half4 main(float2 p) {
  float3 f = squircle(p - float2(52.0, 23.0), float2(51.0, 22.0), float2(24.0), 2.18);
  float d = f.x;
  float cov = 1.0 - smoothstep(-0.72, 0.72, d);
  float depth = max(-d, 0.0);
  float shift = ${glass.outer_refraction.toFixed(1)} * bevel(depth / ${glass.outer_depth.toFixed(1)})
    - ${glass.refraction.toFixed(1)} * bevel(depth / ${glass.depth.toFixed(1)});
  float3 c = backdrop(p + f.yz * shift);
  float facing = dot(f.yz, float2(-0.35, -0.94));
  float nearLight = max(facing, 0.0);
  float farLight = max(-facing, 0.0);
  float e = 1.0 - smoothstep(0.0, 20.0, depth);
  c *= 1.0 - ${glass.inner_shadow.toFixed(2)} * e * e * nearLight;
  c = mix(c, float3(1.0), ${glass.inner_glow.toFixed(2)} * e * e * farLight);
  float rw = max(${glass.rim_width.toFixed(2)}, 0.9);
  float line = gauss((depth - rw * 0.55) / (rw * 0.68));
  float soft = exp(-depth / (rw * 3.2));
  float profile = 0.55 * line + 0.45 * soft;
  float dir = (1.0 - 0.9 * ${glass.dark_edge.toFixed(2)}) * pow(nearLight, 1.6) + pow(farLight, 1.2);
  float key = ${glass.rim_base.toFixed(2)} + (1.0 - ${glass.rim_base.toFixed(2)}) * min(dir, 1.0);
  c = mix(c, float3(1.0), clamp(${glass.rim.toFixed(2)} * key * profile, 0.0, 1.0));
  return half4(half3(c * cov), half(cov));
}
`);

export function WorkspaceDock({ value, onChange, disabled }: {
  value: Workspace;
  onChange: (value: Workspace) => void;
  disabled: boolean;
}) {
  const position = useRef(new Animated.Value(value === 'Code' ? CELL : 0)).current;
  const current = useRef(value);
  current.current = value;
  const start = useRef(0);
  const moveTo = (next: number) => Animated.spring(position, {
    toValue: next, useNativeDriver: true, speed: 24, bounciness: 5,
  }).start();
  useEffect(() => {
    moveTo(value === 'Code' ? CELL : 0);
  // The animated value is stable.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value, position]);
  const pan = useMemo(() => PanResponder.create({
    onMoveShouldSetPanResponderCapture: (_, g) => !disabled && Math.abs(g.dx) > 5 && Math.abs(g.dx) > Math.abs(g.dy),
    onPanResponderGrant: () => {
      start.current = current.current === 'Code' ? CELL : 0;
      position.stopAnimation();
    },
    onPanResponderMove: (_, g) => position.setValue(Math.max(0, Math.min(CELL, start.current + g.dx))),
    onPanResponderRelease: (_, g) => {
      const next = start.current + g.dx >= CELL / 2 ? 'Code' : 'Study';
      onChange(next);
      moveTo(next === 'Code' ? CELL : 0);
    },
    onPanResponderTerminate: () => moveTo(current.current === 'Code' ? CELL : 0),
  // The responder is updated when interaction is disabled.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }), [disabled, onChange, position]);

  return (
    <View style={styles.dock} {...pan.panHandlers}>
      <View pointerEvents="none" style={StyleSheet.absoluteFill}>
        <GlassSurface radius={26} style={styles.track} />
      </View>
      <Animated.View pointerEvents="none" style={[styles.thumb, { transform: [{ translateX: position }] }]}>
        {lens ? (
          <Canvas style={StyleSheet.absoluteFill}>
            <Fill><Shader source={lens} /></Fill>
          </Canvas>
        ) : <GlassSurface radius={23} style={styles.track} />}
      </Animated.View>
      {(['Study', 'Code'] as Workspace[]).map((item) => (
        <Pressable key={item} accessibilityRole="tab" accessibilityState={{ selected: value === item, disabled }}
          disabled={disabled} onPress={() => onChange(item)} style={styles.cell}>
          <Feather name={item === 'Study' ? 'book-open' : 'code'} size={17} color={value === item ? '#205e8d' : '#728797'} />
          <Text style={[styles.label, value === item && styles.selected]}>{item}</Text>
        </Pressable>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  dock: { width: WIDTH, height: 54, padding: 4, borderRadius: 28, flexDirection: 'row', alignSelf: 'center' },
  track: { flex: 1, backgroundColor: 'rgba(225,241,252,0.42)' },
  thumb: { position: 'absolute', left: 4, top: 4, width: CELL, height: 46, borderRadius: 23, overflow: 'hidden' },
  cell: { width: CELL, height: HEIGHT, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
  label: { fontSize: 14, fontWeight: '500', color: '#728797' },
  selected: { color: '#205e8d', fontWeight: '600' },
});
