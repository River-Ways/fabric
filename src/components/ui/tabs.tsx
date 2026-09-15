import { createContext, useContext, useState, type ButtonHTMLAttributes, type HTMLAttributes, type ReactNode } from 'react'
import { cn } from '@/lib/utils'

type TabsContextValue = { value: string; setValue: (value: string) => void }
const TabsContext = createContext<TabsContextValue | null>(null)
const useTabs = () => { const ctx = useContext(TabsContext); if (!ctx) throw new Error('Tabs components must be used inside Tabs'); return ctx }

export function Tabs({ value: controlled, defaultValue, onValueChange, className, children, ...props }: HTMLAttributes<HTMLDivElement> & { value?: string; defaultValue?: string; onValueChange?: (value: string) => void }) {
  const [internal, setInternal] = useState(defaultValue ?? '')
  const value = controlled ?? internal
  const setValue = (next: string) => { if (controlled === undefined) setInternal(next); onValueChange?.(next) }
  return <TabsContext.Provider value={{ value, setValue }}><div className={cn('flex flex-col gap-2', className)} {...props}>{children}</div></TabsContext.Provider>
}

export function TabsList({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div role="tablist" className={cn('inline-flex h-9 w-fit items-center justify-center rounded-lg bg-[var(--av-surface-muted)] p-1 text-[var(--av-text-secondary)]', className)} {...props} /> }
export function TabsTrigger({ value, className, children, ...props }: ButtonHTMLAttributes<HTMLButtonElement> & { value: string; children?: ReactNode }) { const tabs = useTabs(); const active = tabs.value === value; return <button type="button" role="tab" aria-selected={active} onClick={() => tabs.setValue(value)} className={cn('inline-flex h-7 items-center justify-center rounded-md px-3 text-sm font-medium transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] disabled:pointer-events-none disabled:opacity-50', active ? 'bg-[var(--av-surface)] text-[var(--av-text)] shadow-sm' : 'hover:text-[var(--av-text)]', className)} {...props}>{children}</button> }
export function TabsContent({ value, className, ...props }: HTMLAttributes<HTMLDivElement> & { value: string }) { const tabs = useTabs(); if (tabs.value !== value) return null; return <div role="tabpanel" className={cn('mt-2 outline-none', className)} {...props} /> }
