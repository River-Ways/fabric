/**
 * Quality Control System
 * Internal tools for monitoring, debugging, and maintaining app health
 */

import { supabase } from './supabase'

export type LogLevel = 'debug' | 'info' | 'warn' | 'error' | 'critical'

export interface QCLog {
  id: string
  timestamp: string
  level: LogLevel
  message: string
  context?: Record<string, any>
  userId?: string
  businessId?: string
  page?: string
  component?: string
  error?: { name: string; message: string; stack?: string }
}

export interface HealthStatus {
  api: boolean
  database: boolean
  auth: boolean
  realtime: boolean
  storage: boolean
  lastChecked: string
  responseTime?: number
}

export interface PerformanceMetric {
  name: string
  value: number
  unit: string
  timestamp: string
}

export interface QCReport {
  id: string
  type: 'bug' | 'performance' | 'ux' | 'data' | 'security'
  severity: 'low' | 'medium' | 'high' | 'critical'
  title: string
  description: string
  context: Record<string, any>
  status: 'open' | 'investigating' | 'fixed' | 'wontfix'
  createdAt: string
  resolvedAt?: string
  assignee?: string
}

const QC_CONFIG = {
  enabled: import.meta.env.DEV || import.meta.env.VITE_QC_MODE === 'true',
  logRetention: 7 * 24 * 60 * 60 * 1000,
  maxLocalLogs: 1000,
  performanceThreshold: { api: 3000, pageLoad: 5000, interaction: 500 },
}

const QC_STORAGE_KEY = 'avenize_qc_logs'

class QCConsumer {
  private logs: QCLog[] = []
  private listeners: ((log: QCLog) => void)[] = []
  private cachedUserId: string | null = null
  private cachedBusinessId: string | null = null
  private identityResolved = false

  constructor() {
    this.loadFromStorage()
    this.resolveIdentity()
  }

  private async resolveIdentity(): Promise<void> {
    if (this.identityResolved) return
    this.identityResolved = true
    try {
      const { data: { user } } = await supabase.auth.getUser()
      if (user) {
        this.cachedUserId = user.id
        const { data: staff } = await supabase.from('staff').select('business_id').eq('user_id', user.id).maybeSingle()
        this.cachedBusinessId = staff?.business_id ?? null
      }
    } catch {
      // leave nulls — QC logs recorded without attribution
    }
  }

  // QC logs can contain diagnostic context, identifiers and error details.
  // They are useful for the current debugging session but must not survive
  // across browser sessions. Supabase auth storage is intentionally untouched.
  private loadFromStorage() {
    try {
      const stored = sessionStorage.getItem(QC_STORAGE_KEY)
      if (stored) {
        const parsed = JSON.parse(stored)
        this.logs = Array.isArray(parsed)
          ? parsed.filter((log: QCLog) => Date.now() - new Date(log.timestamp).getTime() < QC_CONFIG.logRetention)
          : []
      }
    } catch (e) {
      console.error('Failed to load QC logs:', e)
    }
  }

  private saveToStorage() {
    try {
      const toSave = this.logs.slice(-QC_CONFIG.maxLocalLogs)
      sessionStorage.setItem(QC_STORAGE_KEY, JSON.stringify(toSave))
    } catch (e) {
      console.error('Failed to save QC logs:', e)
    }
  }

  private createLog(level: LogLevel, message: string, context?: Record<string, any>): QCLog {
    return {
      id: crypto.randomUUID(),
      timestamp: new Date().toISOString(),
      level,
      message,
      context,
      page: window.location.pathname,
      userId: this.cachedUserId ?? undefined,
      businessId: this.cachedBusinessId ?? undefined,
    }
  }

  log(level: LogLevel, message: string, context?: Record<string, any>) {
    if (!QC_CONFIG.enabled) return
    const logEntry = this.createLog(level, message, context)
    if (context?.error) {
      logEntry.error = {
        name: context.error.name || 'Error',
        message: context.error.message || String(context.error),
        stack: context.error.stack,
      }
    }
    this.logs.push(logEntry)
    this.saveToStorage()
    this.listeners.forEach(listener => listener(logEntry))
    const styles: Record<LogLevel, string> = {
      debug: 'color: gray',
      info: 'color: blue',
      warn: 'color: orange',
      error: 'color: red',
      critical: 'color: red; font-weight: bold; background: yellow',
    }
    console.log(`%c[QC:${level.toUpperCase()}]`, styles[level], message, context || '')
  }

  debug(message: string, context?: Record<string, any>) { this.log('debug', message, context) }
  info(message: string, context?: Record<string, any>) { this.log('info', message, context) }
  warn(message: string, context?: Record<string, any>) { this.log('warn', message, context) }
  error(message: string, context?: Record<string, any>) { this.log('error', message, context) }
  critical(message: string, context?: Record<string, any>) { this.log('critical', message, context) }

  getLogs(level?: LogLevel): QCLog[] {
    return level ? this.logs.filter(log => log.level === level) : [...this.logs]
  }

  clearLogs() {
    this.logs = []
    try { sessionStorage.removeItem(QC_STORAGE_KEY) } catch { /* ignore storage errors */ }
  }

  subscribe(listener: (log: QCLog) => void) {
    this.listeners.push(listener)
    return () => { this.listeners = this.listeners.filter(l => l !== listener) }
  }
}

export const qc = new QCConsumer()
