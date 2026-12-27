import { MaterialCommunityIcons } from '@expo/vector-icons';
import { useEffect, useMemo, useRef, type ComponentRef } from 'react';
import { Animated, PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { GlassSurface } from './Glass';
import { RustGlassLens } from './RustGlassLens';

export type Workspace = 'Study' | 'Code';
const CELL = 108;
const WIDTH = CELL * 2 + 8;
const HEIGHT = 54;

export function WorkspaceDock({ value, onChange, disabled }: {
  value: Workspace;
  onChange: (value: Workspace) => void;
  disabled: boolean;
}) {
  const dock = useRef<ComponentRef<typeof View>>(null);
  const left = useRef(0);
  const dragging = useRef(false);
  const grabOffset = useRef(CELL / 2);
  const lastPosition = useRef(value === 'Code' ? CELL : 0);
  const current = useRef(value);
  const select = useRef(onChange);
  current.current = value;
  select.current = onChange;
  const position = useRef(new Animated.Value(lastPosition.current)).current;
  const lift = useRef(new Animated.Value(0)).current;

  const settle = (next: number) => {
    lastPosition.current = next;
    Animated.spring(position, {
      toValue: next, useNativeDriver: true, speed: 28, bounciness: 4,
    }).start();
  };
  const setLift = (up: boolean) => {
    Animated.spring(lift, {
      toValue: up ? 1 : 0, useNativeDriver: true, speed: 30, bounciness: 3,
    }).start();
  };
  useEffect(() => {
    settle(value === 'Code' ? CELL : 0);
  // The animated values are stable.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value]);

  const pan = useMemo(() => PanResponder.create({
    onMoveShouldSetPanResponderCapture: (_, g) =>
      !disabled && Math.abs(g.dx) > 4 && Math.abs(g.dx) > Math.abs(g.dy),
    onPanResponderGrant: (_, g) => {
      dragging.current = true;
      position.stopAnimation();
      const selected = current.current === 'Code' ? CELL : 0;
      const touch = g.x0 - left.current - 4;
      grabOffset.current = touch >= selected && touch <= selected + CELL ? touch - selected : CELL / 2;
      setLift(true);
    },
    onPanResponderMove: (_, g) => {
      const next = Math.max(0, Math.min(CELL, g.moveX - left.current - 4 - grabOffset.current));
      lastPosition.current = next;
      position.setValue(next);
    },
    onPanResponderRelease: () => {
      const next = lastPosition.current >= CELL / 2 ? 'Code' : 'Study';
      dragging.current = false;
      select.current(next);
      settle(next === 'Code' ? CELL : 0);
      setLift(false);
    },
    onPanResponderTerminate: () => {
      dragging.current = false;
      settle(current.current === 'Code' ? CELL : 0);
      setLift(false);
    },
  // Recreate the responder only when interaction is enabled or disabled.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }), [disabled, position, lift]);

  return (
    <View ref={dock} style={styles.dock} {...pan.panHandlers}
      onLayout={() => dock.current?.measureInWindow((x) => { left.current = x; })}>
      <View pointerEvents="none" style={StyleSheet.absoluteFill}>
        <GlassSurface clear radius={32} style={styles.track} />
        <RustGlassLens radius={32} />
      </View>
      <Animated.View pointerEvents="none" style={[styles.thumb, {
        transform: [
          { translateX: position },
          { scaleX: lift.interpolate({ inputRange: [0, 1], outputRange: [1, 1.055] }) },
          { scaleY: lift.interpolate({ inputRange: [0, 1], outputRange: [1, 1.1] }) },
        ],
      }]}>
        <GlassSurface clear radius={27} style={styles.track} />
        <RustGlassLens radius={27} />
      </Animated.View>
      {(['Study', 'Code'] as Workspace[]).map((item) => (
        <Pressable key={item} accessibilityRole="tab" accessibilityState={{ selected: value === item, disabled }}
          disabled={disabled}
          onPressIn={() => setLift(true)}
          onPressOut={() => { if (!dragging.current) setLift(false); }}
          onPress={() => select.current(item)} style={styles.cell}>
          <MaterialCommunityIcons
            name={item === 'Study'
              ? value === item ? 'book-open-page-variant' : 'book-open-page-variant-outline'
              : 'code-braces'}
            size={21}
            color={value === item ? '#25313b' : '#69727a'}
          />
          <Text style={[styles.label, value === item && styles.selected]}>{item}</Text>
        </Pressable>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  dock: {
    width: WIDTH, height: HEIGHT + 8, padding: 4, borderRadius: 32,
    flexDirection: 'row', alignSelf: 'center', shadowColor: '#26313b',
    shadowOpacity: 0.12, shadowRadius: 9, shadowOffset: { width: 0, height: 4 }, elevation: 3,
  },
  track: { flex: 1, backgroundColor: 'transparent' },
  thumb: {
    position: 'absolute', left: 4, top: 4, width: CELL, height: HEIGHT,
    borderRadius: 27, overflow: 'hidden', backgroundColor: 'rgba(255,255,255,0.18)',
  },
  cell: { width: CELL, height: HEIGHT, alignItems: 'center', justifyContent: 'center', gap: 2 },
  label: { fontSize: 11, fontWeight: '500', color: '#69727a' },
  selected: { color: '#25313b', fontWeight: '600' },
});
