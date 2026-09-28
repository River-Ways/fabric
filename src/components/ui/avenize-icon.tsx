import type { ComponentType } from 'react'
import {
  Activity, ArrowRight, BriefcaseBusiness, Check, ChevronDown, ChevronLeft,
  ChevronRight, ChevronUp, CircleAlert, CircleCheck, CircleHelp,
  CircleUserRound, Clock3, FileText, FolderKanban, House, Mail, Menu,
  MoreHorizontal, Package, Pencil, Plus, Search, Settings2, ShoppingCart,
  Trash2, Users, X, LoaderCircle, WifiOff, LockKeyhole, RefreshCw,
  type LucideProps,
} from 'lucide-react'

export type AvenizeIconName =
  | 'activity' | 'arrow-right' | 'briefcase' | 'check'
  | 'chevron-down' | 'chevron-left' | 'chevron-right' | 'chevron-up'
  | 'alert' | 'success' | 'help' | 'person' | 'clock' | 'document'
  | 'project' | 'home' | 'mail' | 'menu' | 'more' | 'package' | 'edit'
  | 'add' | 'search' | 'settings' | 'order' | 'delete' | 'people' | 'close'
  | 'loading' | 'offline' | 'lock' | 'refresh'

const icons: Record<AvenizeIconName, ComponentType<LucideProps>> = {
  activity: Activity, 'arrow-right': ArrowRight, briefcase: BriefcaseBusiness,
  check: Check, 'chevron-down': ChevronDown, 'chevron-left': ChevronLeft,
  'chevron-right': ChevronRight, 'chevron-up': ChevronUp, alert: CircleAlert,
  success: CircleCheck, help: CircleHelp, person: CircleUserRound, clock: Clock3,
  document: FileText, project: FolderKanban, home: House, mail: Mail, menu: Menu,
  more: MoreHorizontal, package: Package, edit: Pencil, add: Plus,
  search: Search, settings: Settings2, order: ShoppingCart, delete: Trash2,
  people: Users, close: X, loading: LoaderCircle, offline: WifiOff,
  lock: LockKeyhole, refresh: RefreshCw,
}

export interface AvenizeIconProps extends Omit<LucideProps, 'size'> {
  name: AvenizeIconName
  size?: 'sm' | 'md' | 'lg' | 'xl' | number
}

const sizeMap = { sm: 16, md: 20, lg: 24, xl: 32 } as const

export function AvenizeIcon({
  name, size = 'md', strokeWidth, className = '', ...props
}: AvenizeIconProps) {
  const Icon = icons[name]
  const numericSize = typeof size === 'number' ? size : sizeMap[size]
  const resolvedStroke = strokeWidth ?? (numericSize <= 16 ? 2 : 1.8)

  return (
    <Icon
      {...props}
      size={numericSize}
      strokeWidth={resolvedStroke}
      className={['av-icon', className].filter(Boolean).join(' ')}
      data-size={typeof size === 'number' ? undefined : size}
      aria-hidden={props['aria-label'] ? undefined : true}
    />
  )
}
