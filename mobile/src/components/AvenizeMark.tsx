import { View, type StyleProp, type ViewStyle } from 'react-native'

type Props = {
  size?: number
  color?: string
  accentColor?: string
  monochrome?: boolean
  style?: StyleProp<ViewStyle>
}

/** Native rendering of the canonical Avenize Business Architecture mark. */
export function AvenizeMark({
  size = 64,
  color = '#0B1F44',
  accentColor = '#D4AF37',
  monochrome = false,
  style,
}: Props) {
  const unit = size / 64
  const primary = color
  const accent = monochrome ? color : accentColor

  const plane = (top: number, fill: string, angle: string) => ({
    position: 'absolute' as const,
    top: top * unit,
    left: 7 * unit,
    width: 50 * unit,
    height: 8 * unit,
    backgroundColor: fill,
    transform: [{ rotate: angle }, { translateY: 4 * unit }],
  })

  return (
    <View
      accessible
      accessibilityRole="image"
      accessibilityLabel="Avenize"
      style={[{ width: size, height: size, position: 'relative' }, style]}
    >
      <View style={plane(10, primary, '31.8deg')} />
      <View style={plane(10, primary, '-31.8deg')} />
      <View style={plane(23, accent, '31.8deg')} />
      <View style={plane(23, accent, '-31.8deg')} />
      <View
        style={{
          position: 'absolute',
          top: 39 * unit,
          left: 15 * unit,
          width: 8 * unit,
          height: 16 * unit,
          backgroundColor: primary,
          transform: [{ rotate: '-31.8deg' }],
        }}
      />
      <View
        style={{
          position: 'absolute',
          top: 39 * unit,
          right: 15 * unit,
          width: 8 * unit,
          height: 16 * unit,
          backgroundColor: primary,
          transform: [{ rotate: '31.8deg' }],
        }}
      />
    </View>
  )
}
