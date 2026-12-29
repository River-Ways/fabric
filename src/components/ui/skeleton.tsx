import type { HTMLAttributes } from 'react'
import { Skeleton as CanonicalSkeleton } from '../Skeleton'

/** Compatibility adapter; the canonical Skeleton family owns all loading geometry. */
export function Skeleton({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return (
    <CanonicalSkeleton
      {...props}
      variant="rounded"
      animation="pulse"
      className={className}
    />
  )
}
