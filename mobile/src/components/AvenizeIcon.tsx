import { Ionicons } from '@expo/vector-icons'
import type { ComponentProps } from 'react'
import { colors } from '../theme'

export type AvenizeIconName =
  | 'activity' | 'arrow-right' | 'briefcase' | 'check'
  | 'chevron-down' | 'chevron-left' | 'chevron-right' | 'chevron-up'
  | 'alert' | 'success' | 'help' | 'person' | 'clock' | 'document'
  | 'project' | 'home' | 'mail' | 'menu' | 'more' | 'package' | 'edit'
  | 'add' | 'search' | 'settings' | 'order' | 'delete' | 'people' | 'close'

type IoniconName = ComponentProps<typeof Ionicons>['name']

const icons: Record<AvenizeIconName, IoniconName> = {
  activity: 'pulse-outline',
  'arrow-right': 'arrow-forward-outline',
  briefcase: 'briefcase-outline',
  check: 'checkmark',
  'chevron-down': 'chevron-down',
  'chevron-left': 'chevron-back',
  'chevron-right': 'chevron-forward',
  'chevron-up': 'chevron-up',
  alert: 'alert-circle-outline',
  success: 'checkmark-circle-outline',
  help: 'help-circle-outline',
  person: 'person-circle-outline',
  clock: 'time-outline',
  document: 'document-text-outline',
  project: 'folder-open-outline',
  home: 'home-outline',
  mail: 'mail-outline',
  menu: 'menu-outline',
  more: 'ellipsis-horizontal',
  package: 'cube-outline',
  edit: 'create-outline',
  add: 'add',
  search: 'search-outline',
  settings: 'settings-outline',
  order: 'cart-outline',
  delete: 'trash-outline',
  people: 'people-outline',
  close: 'close',
}

export interface AvenizeIconProps extends Omit<ComponentProps<typeof Ionicons>, 'name' | 'size'> {
  name: AvenizeIconName
  size?: 16 | 20 | 24 | 32 | 40
}

export function AvenizeIcon({ name, size = 20, color = colors.text, ...props }: AvenizeIconProps) {
  return <Ionicons name={icons[name]} size={size} color={color} {...props} />
}
