import { Feather } from '@expo/vector-icons';
import { useEffect, useMemo, useRef } from 'react';
import { Animated, PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { GlassSurface } from './Glass';
import { RustGlassLens } from './RustGlassLens';

export type Workspace = 'Study' | 'Code';
const CELL = 104;
const WIDTH = CELL * 2 + 8;
const HEIGHT = 46;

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
        <GlassSurface clear radius={26} style={styles.track} />
        <RustGlassLens radius={26} />
      </View>
      <Animated.View pointerEvents="none" style={[styles.thumb, { transform: [{ translateX: position }] }]}>
        <GlassSurface clear radius={23} style={styles.track} />
        <RustGlassLens radius={23} />
      </Animated.View>
      {(['Study', 'Code'] as Workspace[]).map((item) => (
        <Pressable key={item} accessibilityRole="tab" accessibilityState={{ selected: value === item, disabled }}
          disabled={disabled} onPress={() => onChange(item)} style={styles.cell}>
          <Feather name={item === 'Study' ? 'book-open' : 'code'} size={17} color={value === item ? '#25313b' : '#6c7379'} />
          <Text style={[styles.label, value === item && styles.selected]}>{item}</Text>
        </Pressable>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  dock: { width: WIDTH, height: 54, padding: 4, borderRadius: 28, flexDirection: 'row', alignSelf: 'center', shadowColor: '#26313b', shadowOpacity: 0.12, shadowRadius: 9, shadowOffset: { width: 0, height: 4 }, elevation: 3 },
  track: { flex: 1, backgroundColor: 'transparent' },
  thumb: { position: 'absolute', left: 4, top: 4, width: CELL, height: 46, borderRadius: 23, overflow: 'hidden', backgroundColor: 'rgba(255,255,255,0.18)' },
  cell: { width: CELL, height: HEIGHT, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
  label: { fontSize: 14, fontWeight: '500', color: '#6c7379' },
  selected: { color: '#25313b', fontWeight: '600' },
});
