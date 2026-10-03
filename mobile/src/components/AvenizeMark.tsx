import { View, type StyleProp, type ViewStyle } from 'react-native'

type Props = { size?: number; color?: string; style?: StyleProp<ViewStyle> }

/** Native rendering of the canonical faceted Avenize mark. */
export function AvenizeMark({ size = 64, color = '#111111', style }: Props) {
  const unit = size / 64
  return (
    <View accessible accessibilityRole="image" accessibilityLabel="Avenize" style={[{ width: size, height: size }, style]}>
      <View style={{ position: 'absolute', top: 8 * unit, left: 12 * unit, width: 40 * unit, height: 10 * unit, backgroundColor: color }} />
      <View style={{ position: 'absolute', top: 20 * unit, left: 12 * unit, width: 8 * unit, height: 24 * unit, backgroundColor: color, transform: [{ skewY: '-28deg' }] }} />
      <View style={{ position: 'absolute', top: 20 * unit, right: 12 * unit, width: 8 * unit, height: 24 * unit, backgroundColor: color, transform: [{ skewY: '28deg' }] }} />
      <View style={{ position: 'absolute', top: 23 * unit, left: 20 * unit, width: 24 * unit, height: 13 * unit, backgroundColor: color }} />
    </View>
  )
}
