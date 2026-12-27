import { PropsWithChildren, useRef } from 'react';
import {
  Animated,
  Platform,
  Pressable,
  StyleProp,
  StyleSheet,
  View,
  ViewStyle,
} from 'react-native';
import { GlassView, isGlassEffectAPIAvailable, isLiquidGlassAvailable } from 'expo-glass-effect';
import { BlurView } from 'expo-blur';

type GlassProps = PropsWithChildren<{
  style?: StyleProp<ViewStyle>;
  tint?: string;
  radius?: number;
}>;

export function GlassSurface({ children, style, tint = 'rgba(255,255,255,0.36)', radius = 24 }: GlassProps) {
  const shape = [styles.surface, { borderRadius: radius }, style];
  if (Platform.OS === 'ios' && isGlassEffectAPIAvailable() && isLiquidGlassAvailable()) {
    return (
      <GlassView
        glassEffectStyle="regular"
        colorScheme="light"
        tintColor={tint}
        style={shape}
      >
        {children}
      </GlassView>
    );
  }
  if (Platform.OS === 'android' || Platform.OS === 'ios') {
    return (
      <BlurView
        tint="light"
        intensity={34}
        experimentalBlurMethod="dimezisBlurView"
        style={shape}
      >
        <View style={styles.androidWash}>{children}</View>
      </BlurView>
    );
  }
  return <View style={[shape, styles.fallback]}>{children}</View>;
}

export function GlassButton({
  children,
  onPress,
  style,
  disabled,
  accessibilityLabel,
  glass = true,
}: PropsWithChildren<{
  onPress: () => void;
  style?: StyleProp<ViewStyle>;
  disabled?: boolean;
  accessibilityLabel?: string;
  glass?: boolean;
}>) {
  const scale = useRef(new Animated.Value(1)).current;
  const pressIn = () =>
    Animated.spring(scale, { toValue: 0.965, useNativeDriver: true, speed: 42, bounciness: 3 }).start();
  const pressOut = () =>
    Animated.spring(scale, { toValue: 1, useNativeDriver: true, speed: 24, bounciness: 8 }).start();
  return (
    <Animated.View style={[{ transform: [{ scale }] }, style]}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={accessibilityLabel}
        disabled={disabled}
        onPress={onPress}
        onPressIn={pressIn}
        onPressOut={pressOut}
        style={({ pressed }) => [styles.button, pressed && styles.pressed, disabled && styles.disabled]}
      >
        {glass && (
          <View pointerEvents="none" style={StyleSheet.absoluteFill}>
            <GlassSurface radius={18} style={styles.buttonGlass} />
          </View>
        )}
        {children}
      </Pressable>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  surface: { overflow: 'hidden', borderColor: 'rgba(255,255,255,0.72)', borderWidth: 1 },
  fallback: { backgroundColor: 'rgba(255,255,255,0.78)' },
  androidWash: {
    flex: 1,
    backgroundColor: 'rgba(255,255,255,0.45)',
  },
  button: {
    minHeight: 44,
    minWidth: 44,
    alignItems: 'center',
    justifyContent: 'center',
    flexDirection: 'row',
    flexGrow: 1,
    gap: 7,
    overflow: 'hidden',
  },
  buttonGlass: { flex: 1 },
  pressed: { opacity: 0.83 },
  disabled: { opacity: 0.42 },
});
