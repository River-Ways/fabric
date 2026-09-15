import { forwardRef, type ButtonHTMLAttributes, type DetailsHTMLAttributes, type HTMLAttributes, type ReactNode } from 'react'
import { cn } from '@/lib/utils'

export function DropdownMenu({ children }: { children: ReactNode }) { return <details className="relative inline-block">{children}</details> }
export const DropdownMenuTrigger = forwardRef<HTMLButtonElement, ButtonHTMLAttributes<HTMLButtonElement>>(({ className, children, ...props }, ref) => <summary className="list-none [&::-webkit-details-marker]:hidden"><button ref={ref} type="button" className={cn('inline-flex items-center justify-center rounded-md text-sm font-medium outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]', className)} {...props}>{children}</button></summary>)
DropdownMenuTrigger.displayName = 'DropdownMenuTrigger'
export const DropdownMenuContent = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement>>(({ className, ...props }, ref) => <div ref={ref} className={cn('absolute right-0 z-50 mt-2 min-w-40 overflow-hidden rounded-md border border-[var(--av-border)] bg-[var(--av-surface)] p-1 text-[var(--av-text)] shadow-lg', className)} {...props} />)
DropdownMenuContent.displayName = 'DropdownMenuContent'
export const DropdownMenuItem = forwardRef<HTMLButtonElement, ButtonHTMLAttributes<HTMLButtonElement>>(({ className, ...props }, ref) => <button ref={ref} type="button" className={cn('relative flex w-full cursor-default select-none items-center rounded-sm px-2 py-1.5 text-sm outline-none transition-colors hover:bg-[var(--av-surface-muted)] focus:bg-[var(--av-surface-muted)] disabled:pointer-events-none disabled:opacity-50', className)} {...props} />)
DropdownMenuItem.displayName = 'DropdownMenuItem'
export const DropdownMenuLabel = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => <div className={cn('px-2 py-1.5 text-xs font-semibold text-[var(--av-text-secondary)]', className)} {...props} />
export const DropdownMenuSeparator = ({ className, ...props }: HTMLAttributes<HTMLHRElement>) => <hr className={cn('my-1 border-0 border-t border-[var(--av-border)]', className)} {...props} />
