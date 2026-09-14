import { useAvenizeDialog } from './AvenizeDialog'
import { useState, useEffect } from 'react'
import { 
  Bug, Activity, Heart, AlertTriangle, Clock, TrendingUp, 
  Database, Zap, Wifi, Shield, RefreshCw, Trash2, Download,
  X, CheckCircle, XCircle, AlertCircle
} from 'lucide-react'
import { qcLogger, performanceMonitor, healthChecker, issueReporter } from '../lib/quality-control'

type TabType = 'logs' | 'performance' | 'health' | 'reports'

export default function QCDashboard() {
  const { alert: dialogAlert, confirm: dialogConfirm, prompt: dialogPrompt } = useAvenizeDialog()
  const [activeTab, setActiveTab] = useState<TabType>('health')
  const [isOpen, setIsOpen] = useState(false)
  const [logs, setLogs] = useState<any[]>([])
  const [healthStatus, setHealthStatus] = useState<any>(null)
  const [stats, setStats] = useState<any>(null)
  const [reports, setReports] = useState<any[]>([])
  const [filterLevel, setFilterLevel] = useState<string>('all')

  useEffect(() => {
    if (isOpen) {
      loadData()
    }
  }, [isOpen, activeTab])

  function loadData() {
    if (activeTab === 'logs') {
      setLogs(qcLogger.getLogs(filterLevel === 'all' ? undefined : filterLevel as any, 100))
      setStats(qcLogger.getStats())
    } else if (activeTab === 'performance') {
      // Performance data will be loaded from metrics
    } else if (activeTab === 'health') {
      healthChecker.checkAll().then(setHealthStatus)
    } else if (activeTab === 'reports') {
      setReports(issueReporter.getReports())
    }
  }

  async function clearAll() {
    if (await dialogConfirm('Clear all QC data? This cannot be undone.')) {
      qcLogger.clearLogs()
      performanceMonitor.clearMetrics()
      issueReporter.clearReports()
      loadData()
    }
  }

  function exportData() {
    const data = {
      logs: qcLogger.getLogs(undefined, 1000),
      metrics: performanceMonitor.getMetrics(undefined, 500),
      reports: issueReporter.getReports(),
      exportedAt: new Date().toISOString(),
    }
    const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' })
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = `qc-export-${new Date().toISOString().split('T')[0]}.json`
    a.click()
    URL.revokeObjectURL(url)
  }

  async function reportIssue() {
    const title = await dialogPrompt('Issue title:')
    if (!title) return
    const description = await dialogPrompt('Description:')
    const severity = await dialogPrompt('Severity (low/medium/high/critical):') || 'medium'
    
    issueReporter.reportBug(title, description || '', {
      page: window.location.pathname,
      userAgent: navigator.userAgent,
      severity,
    })
    loadData()
  }

  if (!isOpen) {
    return (
      <button
        onClick={() => setIsOpen(true)}
        className="fixed bottom-20 right-4 z-50 w-12 h-12 bg-[var(--av-primary, var(--av-primary))] text-white rounded-full shadow-lg flex items-center justify-center hover:bg-[var(--av-primary, var(--av-primary))]/90 transition"
        title="Quality Control"
      >
        <Bug size={20} />
      </button>
    )
  }

  return (
    <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
      <div className="bg-white rounded-2xl shadow-2xl w-full max-w-4xl max-h-[90vh] flex flex-col overflow-hidden">
        {/* Header */}
        <div className="flex items-center justify-between p-4 border-b border-black/10">
          <div className="flex items-center gap-3">
            <Bug size={24} className="text-[var(--av-primary, var(--av-primary))]" />
            <div>
              <h2 className="font-bold">Quality Control Dashboard</h2>
              <p className="text-xs text-black">Internal tools for monitoring and debugging</p>
            </div>
          </div>
          <div className="flex items-center gap-2">
            <button
              onClick={loadData}
              className="p-2 rounded-lg hover:bg-black/10"
              title="Refresh"
            >
              <RefreshCw size={18} />
            </button>
            <button
              onClick={exportData}
              className="p-2 rounded-lg hover:bg-black/10"
              title="Export Data"
            >
              <Download size={18} />
            </button>
            <button
              onClick={() => { void reportIssue() }}
              className="px-3 py-1.5 rounded-lg bg-[var(--av-danger-soft)] text-[var(--av-danger)] text-sm font-medium hover:bg-[var(--av-danger-soft)]"
            >
              Report Issue
            </button>
            <button
              onClick={() => { void clearAll() }}
              className="p-2 rounded-lg hover:bg-black/10 text-[var(--av-danger)]"
              title="Clear All Data"
            >
              <Trash2 size={18} />
            </button>
            <button
              onClick={() => setIsOpen(false)}
              className="p-2 rounded-lg hover:bg-black/10"
            >
              <X size={18} />
            </button>
          </div>
        </div>

        {/* Tabs */}
        <div className="flex border-b border-black/10">
          <TabButton 
            active={activeTab === 'health'} 
            onClick={() => setActiveTab('health')}
            icon={<Heart size={16} />}
            label="Health"
          />
          <TabButton 
            active={activeTab === 'logs'} 
            onClick={() => setActiveTab('logs')}
            icon={<Activity size={16} />}
            label="Logs"
          />
          <TabButton 
            active={activeTab === 'performance'} 
            onClick={() => setActiveTab('performance')}
            icon={<TrendingUp size={16} />}
            label="Performance"
          />
          <TabButton 
            active={activeTab === 'reports'} 
            onClick={() => setActiveTab('reports')}
            icon={<AlertTriangle size={16} />}
            label="Reports"
          />
        </div>

        {/* Content */}
        <div className="flex-1 overflow-y-auto p-4">
          {activeTab === 'health' && <HealthTab status={healthStatus} onCheck={() => healthChecker.checkAll().then(setHealthStatus)} />}
          {activeTab === 'logs' && <LogsTab logs={logs} stats={stats} filterLevel={filterLevel} onFilterChange={setFilterLevel} />}
          {activeTab === 'performance' && <PerformanceTab />}
          {activeTab === 'reports' && <ReportsTab reports={reports} />}
        </div>
      </div>
    </div>
  )
}

function TabButton({ active, onClick, icon, label }: { active: boolean; onClick: () => void; icon: React.ReactNode; label: string }) {
  return (
    <button
      onClick={onClick}
      className={`flex items-center gap-2 px-4 py-3 text-sm font-medium transition border-b-2 ${
        active 
          ? 'border-[var(--av-primary, #0891B2)] text-[var(--av-primary, #0891B2)]' 
          : 'border-transparent text-black hover:text-black/70'
      }`}
    >
      {icon}
      {label}
    </button>
  )
}

function HealthTab({ status, onCheck }: { status: any; onCheck: () => void }) {
  const checks = [
    { key: 'api', label: 'API', icon: <Zap size={18} />, description: 'Supabase API' },
    { key: 'database', label: 'Database', icon: <Database size={18} />, description: 'PostgreSQL' },
    { key: 'auth', label: 'Auth', icon: <Shield size={18} />, description: 'Authentication' },
    { key: 'realtime', label: 'Realtime', icon: <Wifi size={18} />, description: 'WebSocket' },
    { key: 'storage', label: 'Storage', icon: <Database size={18} />, description: 'File Storage' },
  ]

  return (
    <div>
      <div className="flex items-center justify-between mb-4">
        <h3 className="font-semibold">System Health</h3>
        <button
          onClick={onCheck}
          className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-[var(--av-primary, var(--av-primary))] text-white text-sm"
        >
          <RefreshCw size={14} />
          Check Now
        </button>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-5 gap-4">
        {checks.map((check) => {
          const isHealthy = status?.[check.key]
          return (
            <div 
              key={check.key}
              className={`p-4 rounded-xl border-2 ${
                isHealthy 
                  ? 'border-[var(--av-success)]/30 bg-[var(--av-success-soft)]' 
                  : status?.[check.key] === false 
                    ? 'border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)]' 
                    : 'border-black bg-white'
              }`}
            >
              <div className="flex items-center justify-between mb-2">
                {check.icon}
                {isHealthy ? (
                  <CheckCircle size={18} className="text-[var(--av-success)]" />
                ) : status?.[check.key] === false ? (
                  <XCircle size={18} className="text-[var(--av-danger)]" />
                ) : (
                  <div className="w-4 h-4 rounded-full border-2 border-black" />
                )}
              </div>
              <div className="font-medium">{check.label}</div>
              <div className="text-xs text-black">{check.description}</div>
            </div>
          )
        })}
      </div>

      {status?.responseTime && (
        <div className="mt-4 p-3 bg-black/10 rounded-lg">
          <div className="flex items-center gap-2 text-sm">
            <Clock size={14} />
            <span>Last check response time:</span>
            <span className="font-mono font-medium">{Math.round(status.responseTime)}ms</span>
          </div>
          <div className="text-xs text-black mt-1">
            Last checked: {new Date(status.lastChecked).toLocaleString()}
          </div>
        </div>
      )
    </div>
  )
}

function LogsTab({ logs, stats, filterLevel, onFilterChange }: { logs: any[]; stats: any; filterLevel: string; onFilterChange: (level: string) => void }) {
  return (
    <div>
      <div className="flex items-center justify-between mb-4">
        <h3 className="font-semibold">Logs</h3>
        <select
          value={filterLevel}
          onChange={(e) => onFilterChange(e.target.value)}
          className="px-3 py-1.5 rounded-lg border border-black/10 text-sm"
        >
          <option value="all">All levels</option>
          <option value="debug">Debug</option>
          <option value="info">Info</option>
          <option value="warn">Warning</option>
          <option value="error">Error</option>
        </select>
      </div>
      {stats && (
        <div className="grid grid-cols-4 gap-2 mb-4">
          <Stat label="Total" value={stats.total} />
          <Stat label="Errors" value={stats.error} />
          <Stat label="Warnings" value={stats.warn} />
          <Stat label="Info" value={stats.info} />
        </div>
      )}
      <div className="space-y-2">
        {logs.map((log, index) => (
          <div key={log.id || index} className="p-3 rounded-lg border border-black/10 bg-white">
            <div className="flex items-center justify-between text-xs mb-1">
              <span className="font-medium">{log.level}</span>
              <span>{new Date(log.timestamp).toLocaleString()}</span>
            </div>
            <div className="text-sm">{log.message}</div>
          </div>
        ))}
      </div>
    </div>
  )
}

function Stat({ label, value }: { label: string; value: number }) {
  return (
    <div className="p-3 rounded-lg bg-black/5">
      <div className="text-xs text-black">{label}</div>
      <div className="text-lg font-semibold">{value}</div>
    </div>
  )
}

function PerformanceTab() {
  return <div className="text-sm text-black">Performance metrics are available from the monitoring layer.</div>
}

function ReportsTab({ reports }: { reports: any[] }) {
  return (
    <div>
      <h3 className="font-semibold mb-4">Issue Reports</h3>
      <div className="space-y-2">
        {reports.map((report, index) => (
          <div key={report.id || index} className="p-3 rounded-lg border border-black/10 bg-white">
            <div className="font-medium">{report.title}</div>
            <div className="text-sm text-black mt-1">{report.description}</div>
          </div>
        ))}
      </div>
    </div>
  )
}
