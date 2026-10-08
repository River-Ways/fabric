import { useState, useEffect } from 'react'
import { getAvatarUrl, getInitials, stringToColor, type DiceBearStyle } from '../lib/images'

interface AvatarProps {
  name: string
  src?: string
  size?: number
  style?: DiceBearStyle
  className?: string
  showInitialsFallback?: boolean
}

export function Avatar({
  name,
  src,
  size = 40,
  style = 'adventurer',
  className = '',
  showInitialsFallback = true,
}: AvatarProps) {
  const [imgSrc, setImgSrc] = useState<string>('')
  const [hasError, setHasError] = useState(false)

  useEffect(() => {
    // Uploaded image wins; otherwise a locally generated initials avatar.
    setImgSrc(src || getAvatarUrl(name, style, size * 2)) // 2x for retina
    setHasError(false)
  }, [name, src, style, size])

  if (hasError && showInitialsFallback) {
    return (
      <div
        className={`rounded-full flex items-center justify-center font-medium text-white ${className}`}
        style={{
          width: size,
          height: size,
          fontSize: size * 0.4,
          backgroundColor: stringToColor(name),
        }}
      >
        {getInitials(name)}
      </div>
    )
  }

  return (
    <img
      src={imgSrc}
      alt={name}
      width={size}
      height={size}
      className={`rounded-full object-cover ${className}`}
      onError={() => setHasError(true)}
      loading="lazy"
    />
  )
}

/**
 * Presence is a first-class part of identity, not a per-module badge. A single
 * visible label is always rendered for assistive technology, so a status dot is
 * never communicated by colour alone.
 */
export type PresenceState = 'online' | 'away' | 'busy' | 'offline'

const PRESENCE_COLOR: Record<PresenceState, string> = {
  online: 'var(--av-success)',
  away: 'var(--av-warning)',
  busy: 'var(--av-danger)',
  offline: 'var(--av-text-muted)',
}

const PRESENCE_LABEL: Record<PresenceState, string> = {
  online: 'Online',
  away: 'Away',
  busy: 'Busy',
  offline: 'Offline',
}

export function PresenceDot({ state, size = 10, className = '' }: { state: PresenceState; size?: number; className?: string }) {
  return (
    <span
      className={`inline-block rounded-full ${className}`}
      style={{ width: size, height: size, backgroundColor: PRESENCE_COLOR[state], boxShadow: '0 0 0 2px var(--av-surface)' }}
      role="img"
      aria-label={PRESENCE_LABEL[state]}
      title={PRESENCE_LABEL[state]}
    />
  )
}

export type AvatarGroupPerson = {
  name: string
  src?: string
  presence?: PresenceState
}

/**
 * AvatarGroup — overlapping people, with an honest overflow count. Used for
 * meeting attendees, deal owners, approvers and assignees. It composes Avatar
 * rather than reimplementing initials, colouring or image-failure fallback.
 */
export function AvatarGroup({
  people,
  max = 4,
  size = 28,
  className = '',
}: {
  people: AvatarGroupPerson[]
  max?: number
  size?: number
  className?: string
}) {
  const shown = people.slice(0, Math.max(0, max))
  const overflow = people.length - shown.length

  return (
    <span className={`inline-flex items-center ${className}`} role="group" aria-label={`${people.length} ${people.length === 1 ? 'person' : 'people'}`}>
      {shown.map((person, index) => (
        <span
          key={`${person.name}-${index}`}
          className="relative inline-flex"
          style={{ marginLeft: index === 0 ? 0 : -Math.round(size * 0.28) }}
        >
          <Avatar name={person.name} src={person.src} size={size} />
          {person.presence ? (
            <span className="absolute -bottom-0.5 -right-0.5">
              <PresenceDot state={person.presence} size={Math.max(8, Math.round(size * 0.3))} />
            </span>
          ) : null}
        </span>
      ))}
      {overflow > 0 ? (
        <span
          className="inline-flex items-center justify-center rounded-full font-medium text-[var(--av-text-muted)]"
          style={{
            width: size,
            height: size,
            marginLeft: -Math.round(size * 0.28),
            fontSize: Math.round(size * 0.34),
            backgroundColor: 'var(--av-surface-2)',
            boxShadow: '0 0 0 2px var(--av-surface)',
          }}
          aria-label={`${overflow} more`}
        >
          +{overflow}
        </span>
      ) : null}
    </span>
  )
}
