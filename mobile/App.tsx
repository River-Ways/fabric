import { StatusBar } from 'expo-status-bar'
import { NavigationContainer } from '@react-navigation/native'
import { createNativeStackNavigator } from '@react-navigation/native-stack'
import { createBottomTabNavigator } from '@react-navigation/bottom-tabs'
import { SafeAreaProvider, useSafeAreaInsets } from 'react-native-safe-area-context'
import { Ionicons } from '@expo/vector-icons'
import { ActivityIndicator, Text, View } from 'react-native'
import { useFonts } from '@expo-google-fonts/hanken-grotesk/useFonts'
import { HankenGrotesk_400Regular } from '@expo-google-fonts/hanken-grotesk/400Regular'
import { HankenGrotesk_500Medium } from '@expo-google-fonts/hanken-grotesk/500Medium'
import { HankenGrotesk_600SemiBold } from '@expo-google-fonts/hanken-grotesk/600SemiBold'
import { HankenGrotesk_700Bold } from '@expo-google-fonts/hanken-grotesk/700Bold'
import { HankenGrotesk_800ExtraBold } from '@expo-google-fonts/hanken-grotesk/800ExtraBold'

import { AuthProvider, useAuth } from './src/lib/AuthContext'
import { colors, fontSize, spacing } from './src/theme'
import { isConfigured } from './src/lib/supabase'

import LoginScreen from './src/components/LoginScreen'
import CaptureScreen from './src/components/CaptureScreen'
import ObserverScreen from './src/components/ObserverScreen'
import TasksScreen from './src/components/TasksScreen'
import SarahScreen from './src/components/SarahScreen'
import MoreScreen from './src/components/MoreScreen'

const Stack = createNativeStackNavigator()
const Tab = createBottomTabNavigator()

function MainTabs() {
  const insets = useSafeAreaInsets()
  return (
    <Tab.Navigator
      screenOptions={({ route }) => ({
        headerStyle: { backgroundColor: colors.surface, elevation: 0, shadowOpacity: 0, borderBottomWidth: 1, borderBottomColor: colors.border },
        headerTintColor: colors.text,
        headerTitleStyle: { fontFamily: 'HankenGrotesk_700Bold', fontWeight: '700', fontSize: 17 },
        headerShadowVisible: false,
        tabBarActiveTintColor: colors.primary,
        tabBarInactiveTintColor: colors.textTertiary,
        tabBarHideOnKeyboard: true,
        tabBarLabelStyle: { fontFamily: 'HankenGrotesk_600SemiBold', fontSize: 11, fontWeight: '600', marginBottom: 2 },
        tabBarStyle: { backgroundColor: colors.surface, borderTopColor: colors.border, height: 58 + insets.bottom, paddingBottom: Math.max(insets.bottom, 8), paddingTop: 6, elevation: 0 },
        tabBarIcon: ({ color, size }) => {
          const icons: Record<string, any> = { Capture: 'add-circle-outline', Snapshot: 'pulse-outline', Tasks: 'checkmark-circle-outline', Sarah: 'chatbubble-ellipses-outline', More: 'menu-outline' }
          return <Ionicons name={icons[route.name] || 'ellipse-outline'} color={color} size={size} />
        },
      })}
    >
      <Tab.Screen name="Capture" component={CaptureScreen} options={{ title: 'Capture' }} />
      <Tab.Screen name="Snapshot" component={ObserverScreen} options={{ title: 'Snapshot' }} />
      <Tab.Screen name="Tasks" component={TasksScreen} options={{ title: 'Tasks' }} />
      <Tab.Screen name="Sarah" component={SarahScreen} options={{ title: 'Sarah' }} />
      <Tab.Screen name="More" component={MoreScreen} options={{ title: 'More' }} />
    </Tab.Navigator>
  )
}

function RootNavigator() {
  const { session, loading } = useAuth()
  if (loading) return <View style={{ flex: 1, justifyContent: 'center', alignItems: 'center', backgroundColor: colors.surface2 }}><ActivityIndicator size="large" color={colors.primary} /></View>
  return <Stack.Navigator screenOptions={{ headerShown: false }}>{session ? <Stack.Screen name="Main" component={MainTabs} /> : <Stack.Screen name="Login" component={LoginScreen} />}</Stack.Navigator>
}

export default function App() {
  const [fontsLoaded] = useFonts({ HankenGrotesk_400Regular, HankenGrotesk_500Medium, HankenGrotesk_600SemiBold, HankenGrotesk_700Bold, HankenGrotesk_800ExtraBold })

  if (!fontsLoaded) return <View style={{ flex: 1, justifyContent: 'center', alignItems: 'center', backgroundColor: colors.surface }}><ActivityIndicator size="large" color={colors.primary} /></View>

  return (
    <SafeAreaProvider>
      <AuthProvider>
        <NavigationContainer>
          {!isConfigured && <View style={{ backgroundColor: colors.warning, padding: spacing.sm }}><Text style={{ color: colors.text, fontFamily: 'HankenGrotesk_400Regular', fontSize: fontSize.xs, textAlign: 'center' }}>Avenize is waiting for its secure environment configuration.</Text></View>}
          <StatusBar style="dark" />
          <RootNavigator />
        </NavigationContainer>
      </AuthProvider>
    </SafeAreaProvider>
  )
}
