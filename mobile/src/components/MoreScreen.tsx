import { Image, View, Text, TouchableOpacity, ScrollView, StyleSheet } from 'react-native'
import { useAuth } from '../lib/AuthContext'
import { colors, spacing, radius, fontSize } from '../theme'
import { Ionicons } from '@expo/vector-icons'

export default function MoreScreen({ navigation }: { navigation: any }) {
  const { staff, signOut } = useAuth()
  const firstName = (staff?.full_name || staff?.name || 'there').split(' ')[0]

  const items = [
    { label: 'Business snapshot', icon: 'pulse-outline', route: 'Snapshot' },
    { label: 'Priority tasks', icon: 'checkmark-done-outline', route: 'Tasks' },
    { label: 'Talk to Sarah', icon: 'chatbubble-ellipses-outline', route: 'Sarah' },
    { label: 'Capture an update', icon: 'sparkles-outline', route: 'Capture' },
  ]

  return (
    <ScrollView style={styles.flex} contentContainerStyle={styles.container} showsVerticalScrollIndicator={false}>
      <View style={styles.profile}>
        {staff?.avatar_url ? (
          <Image source={{ uri: staff.avatar_url }} style={styles.avatarImage} />
        ) : (
          <View style={styles.avatarPlaceholder} />
        )}
        <View style={styles.profileCopy}>
          <Text style={styles.greeting}>Good to have you here, {firstName}.</Text>
          <Text style={styles.business}>{staff?.business_name || 'Your business'}</Text>
          <Text style={styles.role}>{staff?.role || 'Team member'}</Text>
        </View>
      </View>

      {items.map((it) => (
        <TouchableOpacity key={it.label} style={styles.row} onPress={() => navigation.navigate(it.route)} activeOpacity={0.7}>
          <View style={styles.iconBox}><Ionicons name={it.icon as any} size={21} color={colors.primary} /></View>
          <Text style={styles.rowLabel}>{it.label}</Text>
          <Ionicons name="chevron-forward" size={18} color={colors.textTertiary} />
        </TouchableOpacity>
      ))}

      <View style={styles.footerCard}>
        <Text style={styles.footerTitle}>Avenize</Text>
        <Text style={styles.footerText}>Your business companion for fast decisions, updates and attention.</Text>
      </View>

      <TouchableOpacity style={[styles.row, styles.signOut]} onPress={signOut} activeOpacity={0.7}>
        <View style={styles.iconBox}><Ionicons name="log-out-outline" size={21} color={colors.danger} /></View>
        <Text style={[styles.rowLabel, { color: colors.danger }]}>Sign out</Text>
      </TouchableOpacity>
    </ScrollView>
  )
}

const styles = StyleSheet.create({
  flex: { flex: 1, backgroundColor: colors.surface2 },
  container: { padding: spacing.lg, paddingBottom: spacing.xxl, gap: spacing.sm },
  profile: { flexDirection: 'row', alignItems: 'center', gap: spacing.md, marginBottom: spacing.md, backgroundColor: colors.surface, padding: spacing.lg, borderRadius: radius.lg, borderWidth: 1, borderColor: colors.border },
  avatarImage: { width: 52, height: 52, borderRadius: 26 },
  avatarPlaceholder: { width: 52, height: 52, borderRadius: 26, borderWidth: 1, borderColor: colors.border, backgroundColor: colors.surface2 },
  profileCopy: { flex: 1, gap: 3 },
  greeting: { fontSize: fontSize.md, fontWeight: '700', color: colors.text },
  business: { fontSize: fontSize.sm, color: colors.textSecondary },
  role: { fontSize: fontSize.xs, color: colors.textTertiary },
  row: { flexDirection: 'row', alignItems: 'center', gap: spacing.md, backgroundColor: colors.surface, minHeight: 56, paddingHorizontal: spacing.md, borderRadius: radius.md, borderWidth: 1, borderColor: colors.border },
  iconBox: { width: 36, height: 36, borderRadius: 10, backgroundColor: colors.surface2, justifyContent: 'center', alignItems: 'center' },
  rowLabel: { flex: 1, fontSize: fontSize.md, color: colors.text, fontWeight: '600' },
  footerCard: { paddingHorizontal: spacing.sm, paddingVertical: spacing.md, gap: spacing.xs, marginTop: spacing.md },
  footerTitle: { color: colors.text, fontSize: fontSize.sm, fontWeight: '700' },
  footerText: { color: colors.textSecondary, fontSize: fontSize.xs, lineHeight: 18 },
  signOut: { marginTop: spacing.md },
})
