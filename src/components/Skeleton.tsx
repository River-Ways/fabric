/**
 * Avenize skeleton primitives.
 * Loading communicates structure and state without adding brand-specific
 * gradients or decorative effects.
 */

import type { CSSProperties, HTMLAttributes } from 'react'

const BRAND = {
  surface: 'var(--av-surface-2)',
  surfaceElevated: 'var(--av-surface)',
  border: 'var(--av-border)',
}

export interface SkeletonProps extends Omit<HTMLAttributes<HTMLDivElement>, 'width' | 'height'> {
  width?: string | number
  height?: string | number
  variant?: 'text' | 'circular' | 'rectangular' | 'rounded'
  animation?: 'pulse' | 'wave' | 'none'
}

export function Skeleton({
  className = '',
  width,
  height,
  variant = 'text',
  animation = 'wave',
  style,
  ...props
}: SkeletonProps) {
  const effectiveAnimation = animation === 'wave' ? 'pulse' : animation
  const baseStyles: CSSProperties = {
    width: width ? (typeof width === 'number' ? `${width}px` : width) : '100%',
    height: height ? (typeof height === 'number' ? `${height}px` : height) : '1em',
    backgroundColor: BRAND.surface,
  }

  const variantStyles = {
    text: { borderRadius: 'var(--av-radius-sm)' },
    circular: { borderRadius: '50%' },
    rectangular: { borderRadius: '0' },
    rounded: { borderRadius: 'var(--av-radius-control)' },
  }

  return (
    <div
      {...props}
      className={`${className ?? ''} ${effectiveAnimation === 'pulse' ? 'animate-pulse' : ''}`.trim()}
      style={{
        ...baseStyles,
        ...variantStyles[variant],
        ...style,
      }}
      aria-hidden="true"
    />
  )
}

export function SkeletonText({ lines = 3 }: { lines?: number; spacing?: number }) {
  return (
    <div className="space-y-2" aria-hidden="true">
      {Array.from({ length: lines }).map((_, i) => (
        <Skeleton
          key={i}
          height={16}
          width={i === lines - 1 ? '60%' : '100%'}
        />
      ))}
    </div>
  )
}

export function CardSkeleton() {
  return (
    <div
      className="rounded-xl p-4 space-y-3"
      style={{ backgroundColor: BRAND.surfaceElevated }}
      aria-hidden="true"
    >
      <Skeleton height={16} width="30%" />
      <Skeleton height={32} width="50%" />
      <SkeletonText lines={2} />
      <div className="flex gap-2">
        <Skeleton width={80} height={32} variant="rounded" />
        <Skeleton width={80} height={32} variant="rounded" />
      </div>
    </div>
  )
}

export function ListSkeleton({ items = 5 }: { items?: number }) {
  return (
    <div
      className="rounded-xl overflow-hidden"
      style={{ backgroundColor: BRAND.surfaceElevated }}
      aria-hidden="true"
    >
      {Array.from({ length: items }).map((_, i) => (
        <div
          key={i}
          className="px-4 py-3 flex items-center gap-3"
          style={{ borderTop: i > 0 ? `1px solid ${BRAND.border}` : undefined }}
        >
          <Skeleton variant="circular" width={40} height={40} />
          <div className="flex-1">
            <Skeleton height={14} width="40%" className="mb-1" />
            <Skeleton height={12} width="60%" />
          </div>
          <Skeleton height={24} width={60} variant="rounded" />
        </div>
      ))}
    </div>
  )
}

export function TableSkeleton({ rows = 5, columns = 4 }: { rows?: number; columns?: number }) {
  return (
    <div
      className="rounded-xl overflow-hidden"
      style={{ border: `1px solid ${BRAND.border}` }}
      aria-hidden="true"
    >
      <div className="flex gap-4 p-3" style={{ backgroundColor: BRAND.surface }}>
        {Array.from({ length: columns }).map((_, i) => (
          <Skeleton key={i} height={16} className="flex-1" />
        ))}
      </div>
      {Array.from({ length: rows }).map((_, rowIndex) => (
        <div
          key={rowIndex}
          className="flex gap-4 p-3"
          style={{
            borderTop: rowIndex > 0 ? `1px solid ${BRAND.border}` : undefined,
          }}
        >
          {Array.from({ length: columns }).map((_, colIndex) => (
            <Skeleton key={colIndex} height={14} className="flex-1" />
          ))}
        </div>
      ))}
    </div>
  )
}

export function DashboardSkeleton() {
  return (
    <div className="space-y-6" aria-hidden="true">
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        {[1, 2, 3].map((i) => (
          <Skeleton key={i} height={100} variant="rounded" />
        ))}
      </div>
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        <Skeleton height={300} variant="rounded" />
        <Skeleton height={300} variant="rounded" />
      </div>
    </div>
  )
}

export function PageSkeleton() {
  return (
    <div aria-hidden="true">
      <Skeleton height={32} width="40%" className="mb-6" />
      <DashboardSkeleton />
    </div>
  )
}

export function FormSkeleton() {
  return (
    <div className="space-y-4" aria-hidden="true">
      {[1, 2, 3].map((i) => (
        <div key={i}>
          <Skeleton height={14} width="25%" className="mb-2" />
          <Skeleton height={44} variant="rounded" />
        </div>
      ))}
      <Skeleton height={44} width={120} variant="rounded" className="mt-6" />
    </div>
  )
}
