import { formatDate, formatDateTime } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import AvenizeState from '../components/AvenizeState'
import { useState, useEffect, useCallback } from 'react'
import {
  Plus, Check, Circle, Clock, Trash2, X, MessageSquare, Timer,
  CheckCircle2, AlertCircle, User, GitBranch, FolderKanban,
} from 'lucide-react'
import { supabase } from '../lib/supabase'
import { logPlatformActivity } from '../lib/riverwaysActivity'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import FeatureSuggestions from '../components/FeatureSuggestions'
import type { Staff } from '../lib/AuthContext'

type TaskStatus = 'todo' | 'in_progress' | 'done'
type Priority = 'low' | 'medium' | 'high' | 'urgent'
type ReviewStatus = 'pending' | 'satisfactory' | 'needs_rework'

type Task = {
  id: string
  title: string
  description?: string | null
  status: TaskStatus
  due_date?: string | null
  assignee_id?: string | null
  priority: Priority
  estimated_hours?: number | null
  actual_hours?: number | null
  review_status?: ReviewStatus
  review_comment?: string | null
  reviewed_by?: string | null
  reviewed_at?: string | null
  created_at: string
  business_id?: string
  created_by?: string | null
  project_id?: string | null
}

type ProjectOption = { id: string; name: string }

type TaskComment = {
  id: string
  body: string
  author_id?: string | null
  created_at: string
}

type TimeLog = {
  id: string
  hours: number
  note?: string | null
  staff_id?: string | null
  logged_at: string
}

const PRIORITY_COLORS: Record<Priority, string> = {
  low: 'bg-[var(--av-surface-3)] text-[var(--av-text-secondary)]',
  medium: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  high: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  urgent: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
}

const STATUS_LABELS: Record<TaskStatus, string> = {
  todo: 'To Do',
  in_progress: 'In Progress',
  done: 'Done',
}

const REVIEW_BADGE: Record<ReviewStatus, { label: string; cls: string; icon: typeof Check }> = {
  pending: { label: 'Review', cls: 'bg-[var(--av-surface-3)] text-[var(--av-text-secondary)]', icon: Clock },
  satisfactory: { label: 'Satisfactory', cls: 'bg-[var(--av-success-soft)] text-[var(--av-success)]', icon: CheckCircle2 },
  needs_rework: { label: 'Needs Rework', cls: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]', icon: AlertCircle },
}

export default function Tasks() {
  const { staff } = useAuth()
  const { activeBusinessId, accessibleBusinesses } = useBusiness()
  const businessId = activeBusinessId ?? undefined
  const activeRoles = accessibleBusinesses.filter(item => item.business_id === businessId).map(item => item.access_role)
  const [activeStaffId, setActiveStaffId] = useState<string | null>(null)
  const { showToast } = useToast()
  const [tasks, setTasks] = useState<Task[]>([])
  const [teamMembers, setTeamMembers] = useState<Staff[]>([])
  const [projects, setProjects] = useState<ProjectOption[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [filter, setFilter] = useState<'all' | TaskStatus>('all')

  const [showForm, setShowForm] = useState(false)
  const [deleteTarget, setDeleteTarget] = useState<Task | null>(null)
  const [deleting, setDeleting] = useState(false)
  const [newTitle, setNewTitle] = useState('')
  const [newDesc, setNewDesc] = useState('')
  const [newAssignee, setNewAssignee] = useState('')
  const [newDue, setNewDue] = useState('')
  const [newPriority, setNewPriority] = useState<Priority>('medium')
  const [newEstimate, setNewEstimate] = useState('')
  const [newProject, setNewProject] = useState('')

  const [selectedTask, setSelectedTask] = useState<Task | null>(null)
  const [dependencyTasks, setDependencyTasks] = useState<Task[]>([])

  // Any authenticated staff member may create their own task; management-only
  // assignment actions elsewhere use canManage. RLS is the real boundary —
  // this gate was over-restrictive and left staff users with no way to start.
  const canCreate = !!activeStaffId
  const canManage = activeRoles.some(role => ['owner', 'admin', 'manager', 'team_lead'].includes(role))

  const memberName = useCallback(
    (id?: string | null) =>
      teamMembers.find((m) => m.id === id)?.full_name ||
      teamMembers.find((m) => m.id === id)?.name ||
      null,
    [teamMembers],
  )

  const loadData = useCallback(async () => {
    if (!businessId) {
      setLoadError('Choose a business workspace to view tasks.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const [tasksRes, membersRes, projectsRes] = await Promise.all([
        supabase
          .from('tasks')
          .select('*')
          .eq('business_id', businessId)
          .order('created_at', { ascending: false }),
        supabase
          .from('staff')
          .select('id, user_id, full_name, name, role, job_title')
          .eq('business_id', businessId)
          .eq('active', true)
          .eq('is_active', true),
        supabase
          .from('projects')
          .select('id, name')
          .eq('business_id', businessId)
          .order('name'),
      ])
      const failed = tasksRes.error || membersRes.error || projectsRes.error
      if (failed) throw failed
      setTasks((tasksRes.data as Task[]) ?? [])
      setTeamMembers((membersRes.data as Staff[]) ?? [])
      setActiveStaffId(membersRes.data?.find(member => member.user_id === staff?.user_id)?.id ?? null)
      setProjects((projectsRes.data as ProjectOption[]) ?? [])
    } catch (failure) {
      console.error('Tasks workspace could not be loaded:', failure)
      setLoadError('Tasks, team members or project options could not be loaded. Existing task data has been preserved.')
    } finally {
      setLoading(false)
    }
  }, [businessId, staff?.user_id])

  useEffect(() => {
    setTasks([])
    setTeamMembers([])
    setProjects([])
    setActiveStaffId(null)
    setSelectedTask(null)
    setLoadError(null)
    void loadData()
  }, [loadData])

  const resetForm = () => {
    setNewTitle('')
    setNewDesc('')
    setNewAssignee('')
    setNewDue('')
    setNewPriority('medium')
    setNewEstimate('')
    setNewProject('')
    setShowForm(false)
  }

  const addTask = async () => {
    if (!newTitle.trim() || !businessId || !activeStaffId) return
    const est = newEstimate.trim() ? parseFloat(newEstimate) : null
    const payload = {
      title: newTitle.trim(),
      description: newDesc.trim() || null,
      business_id: businessId,
      created_by: activeStaffId,
      status: 'todo' as TaskStatus,
      priority: newPriority,
      assignee_id: newAssignee || null,
      due_date: newDue || null,
      estimated_hours: est && !isNaN(est) ? est : null,
      // tasks.project_id existed but nothing ever set it, so a task could never
      // be attached to the project it belongs to.
      project_id: newProject || null,
    }
    try {
      const { data, error } = await supabase.from('tasks').insert(payload).select().single()
      if (error) throw error
      logPlatformActivity('task.created', {
        feature: 'tasks',
        businessId,
        result: 'completed',
      })
      setTasks((prev) => [data as Task, ...prev])
      resetForm()
      showToast('Task created and assigned', 'success')
    } catch (error) {
      console.warn('Could not save task:', (error as any)?.message)
      showToast('Failed to create task', 'error')
    }
  }

  const updateTask = async (id: string, patch: Partial<Task>) => {
    setTasks((prev) => prev.map((t) => (t.id === id ? { ...t, ...patch } : t)))
    setSelectedTask((prev) => (prev && prev.id === id ? { ...prev, ...patch } : prev))
    try {
      const { error } = await supabase
        .from('tasks')
        .update(patch)
        .eq('id', id)
        .eq('business_id', staff!.business_id!)
      if (error) throw error
    } catch (error) {
      console.warn('Could not update task:', (error as any)?.message)
      showToast('Failed to update task', 'error')
      await loadData()
    }
  }

  const toggleStatus = (task: Task) => {
    const order: TaskStatus[] = ['todo', 'in_progress', 'done']
    const next = order[(order.indexOf(task.status) + 1) % 3]
    updateTask(task.id, { status: next })
  }

  const deleteTask = (id: string) => {
    const task = tasks.find(item => item.id === id)
    if (task) setDeleteTarget(task)
  }

  const confirmDeleteTask = async () => {
    if (!deleteTarget || !businessId || deleting) return
    setDeleting(true)
    try {
      const { error } = await supabase
        .from('tasks')
        .delete()
        .eq('id', deleteTarget.id)
        .eq('business_id', businessId)
      if (error) throw error
      setTasks(prev => prev.filter(task => task.id !== deleteTarget.id))
      setDeleteTarget(null)
      setSelectedTask(null)
      showToast('Task deleted', 'success')
    } catch (error) {
      console.warn('Could not delete task:', (error as any)?.message)
      showToast('The task was not deleted. Refresh the list and check your access.', 'error')
      await loadData()
    } finally {
      setDeleting(false)
    }
  }

  const filtered = filter === 'all' ? tasks : tasks.filter((t) => t.status === filter)
  const stats = {
    total: tasks.length,
    todo: tasks.filter((t) => t.status === 'todo').length,
    in_progress: tasks.filter((t) => t.status === 'in_progress').length,
    done: tasks.filter((t) => t.status === 'done').length,
  }

  const totalEstimated = tasks.reduce((s, t) => s + (t.estimated_hours || 0), 0)
  const totalActual = tasks.reduce((s, t) => s + (t.actual_hours || 0), 0)

  if (loading) {
    return (
      <div className="max-w-4xl mx-auto">
        <div className="animate-pulse space-y-4">
          <div className="h-8 bg-[var(--av-surface-elevated)] rounded w-1/4"></div>
          <div className="grid grid-cols-4 gap-3">
            {[1, 2, 3, 4].map((i) => (
              <div key={i} className="h-20 bg-[var(--av-surface-elevated)] rounded-xl"></div>
            ))}
          </div>
        </div>
      </div>
    )
  }

  if (loadError && !loading) {
    return (
      <div className="max-w-4xl mx-auto">
        <AvenizePageHeader title="Tasks" />
        <AvenizeState kind="error" title="Tasks are unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadData() }} />
      </div>
    )
  }

  return (
    <div className="max-w-4xl mx-auto">
      <AvenizePageHeader title="Tasks">
        {canCreate && (
          <button
            onClick={() => setShowForm((v) => !v)}
            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm hover:opacity-90"
          >
            <Plus size={16} />
            {showForm ? 'Cancel' : canManage ? 'Assign Task' : 'New Task'}
          </button>
        )}
      </AvenizePageHeader>

      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 mb-6">
        {[
          { key: 'all', label: 'All', value: stats.total },
          { key: 'todo', label: 'To Do', value: stats.todo },
          { key: 'in_progress', label: 'In Progress', value: stats.in_progress },
          { key: 'done', label: 'Done', value: stats.done },
        ].map((stat) => (
          <button
            key={stat.key}
            onClick={() => setFilter(stat.key as any)}
            className={`bg-[var(--av-surface-elevated)] rounded-xl p-3 border text-center transition ${
              filter === stat.key
                ? 'border-[var(--av-primary)] ring-2 ring-[var(--av-primary)]/20'
                : 'border-[var(--av-border)]'
            }`}
          >
            <p className="text-2xl font-bold">{stat.value}</p>
            <p className="text-xs text-[var(--av-text)]">{stat.label}</p>
          </button>
        ))}
      </div>

      {(totalEstimated > 0 || totalActual > 0) && (
        <div className="bg-[var(--av-surface-elevated)] rounded-xl p-3 border border-[var(--av-border)] mb-6 flex items-center gap-4 text-sm">
          <Timer size={16} className="text-[var(--av-text-muted)]" />
          <span className="text-[var(--av-text)]">
            Time tracked: <b>{totalActual}h</b> logged / <b>{totalEstimated}h</b> estimated
          </span>
        </div>
      )}

      {showForm && canCreate && (
        <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)] mb-6 space-y-3">
          <input
            value={newTitle}
            onChange={(e) => setNewTitle(e.target.value)}
            placeholder="Task title..."
            className="w-full rounded-lg border border-[var(--av-border)] px-4 py-2 text-sm"
            autoFocus
          />
          <textarea
            value={newDesc}
            onChange={(e) => setNewDesc(e.target.value)}
            placeholder="Description / instructions (optional)..."
            rows={2}
            className="w-full rounded-lg border border-[var(--av-border)] px-4 py-2 text-sm resize-none"
          />
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
            <div>
              <label className="block text-xs text-[var(--av-text-muted)] mb-1">Assign to</label>
              <select
                value={newAssignee}
                onChange={(e) => setNewAssignee(e.target.value)}
                className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-[var(--av-surface-elevated)]"
              >
                <option value="">Unassigned</option>
                {teamMembers.map((m) => (
                  <option key={m.id} value={m.id}>
                    {m.full_name || m.name} {m.role !== 'staff' ? `(${m.role})` : ''}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="block text-xs text-[var(--av-text-muted)] mb-1">Due date</label>
              <input
                type="date"
                value={newDue}
                onChange={(e) => setNewDue(e.target.value)}
                className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
              />
            </div>
            <div>
              <label className="block text-xs text-[var(--av-text-muted)] mb-1">Priority</label>
              <select
                value={newPriority}
                onChange={(e) => setNewPriority(e.target.value as Priority)}
                className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-[var(--av-surface-elevated)]"
              >
                <option value="low">Low</option>
                <option value="medium">Medium</option>
                <option value="high">High</option>
                <option value="urgent">Urgent</option>
              </select>
            </div>
            {projects.length > 0 && (
              <div>
                <label className="block text-xs text-[var(--av-text-muted)] mb-1">Project</label>
                <select
                  value={newProject}
                  onChange={(e) => setNewProject(e.target.value)}
                  className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-[var(--av-surface-elevated)]"
                >
                  <option value="">No project</option>
                  {projects.map((p) => (
                    <option key={p.id} value={p.id}>{p.name}</option>
                  ))}
                </select>
              </div>
            )}
            <div>
              <label className="block text-xs text-[var(--av-text-muted)] mb-1">Est. hours</label>
              <input
                type="number"
                min="0"
                step="0.5"
                value={newEstimate}
                onChange={(e) => setNewEstimate(e.target.value)}
                placeholder="—"
                className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
              />
            </div>
          </div>
          <div className="flex gap-2 justify-end">
            <button onClick={resetForm} className="px-4 py-2 rounded-lg text-sm text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]">
              Cancel
            </button>
            <button
              onClick={addTask}
              disabled={!newTitle.trim()}
              className="px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50 hover:opacity-90"
            >
              Create & Assign
            </button>
          </div>
        </div>
      )}

      <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] overflow-hidden">
        {filtered.length === 0 ? (
          <div className="p-10 text-center text-[var(--av-text)]">
            <Circle size={36} className="mx-auto mb-3 text-[var(--av-primary)]/60" />
            {filter === 'all' && tasks.length === 0 ? (
              <>
                <p className="font-medium mb-1">Set your first task</p>
                <p className="text-sm text-[var(--av-text-muted)] mb-4 max-w-xs mx-auto">
                  Work starts here. Create the first thing you need to do — assign it,
                  set a due date, and track it from To Do to Done.
                </p>
                {canCreate && (
                  <button
                    onClick={() => setShowForm(true)}
                    className="inline-flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm hover:opacity-90"
                  >
                    <Plus size={16} />
                    Create your first task
                  </button>
                )}
              </>
            ) : (
              <p className="text-sm text-[var(--av-text-muted)]">No {filter !== 'all' ? filter.replace('_', ' ') : ''} tasks match this filter.</p>
            )}
          </div>
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {filtered.map((task) => {
              const assignee = memberName(task.assignee_id)
              const review = REVIEW_BADGE[task.review_status || 'pending']
              const projectName = task.project_id
                ? projects.find((p) => p.id === task.project_id)?.name
                : null
              const isOverdue =
                !!task.due_date &&
                task.status !== 'done' &&
                new Date(task.due_date) < new Date(new Date().toDateString())
              return (
                <div
                  key={task.id}
                  className="p-4 hover:bg-[var(--av-surface-2)] group cursor-pointer"
                  onClick={() => setSelectedTask(task)}
                >
                  <div className="flex items-center gap-3">
                    <button
                      onClick={(e) => {
                        e.stopPropagation()
                        toggleStatus(task)
                      }}
                      className={`shrink-0 w-6 h-6 rounded-full border-2 flex items-center justify-center transition ${
                        task.status === 'done'
                          ? 'bg-[var(--av-success-soft)] border-green-500 text-white'
                          : task.status === 'in_progress'
                            ? 'border-amber-400 text-amber-400'
                            : 'border-[var(--av-border-strong)] hover:border-[var(--av-border-strong)]'
                      }`}
                    >
                      {task.status === 'done' && <Check size={14} />}
                      {task.status === 'in_progress' && <Clock size={12} />}
                    </button>
                    <div className="flex-1 min-w-0">
                      <p
                        className={`text-sm truncate ${
                          task.status === 'done' ? 'line-through text-[var(--av-text-muted)]' : 'text-[var(--av-text)]'
                        }`}
                      >
                        {task.title}
                      </p>
                      <div className="flex items-center gap-2 mt-0.5 flex-wrap">
                        <span className="text-xs text-[var(--av-text-muted)]">{STATUS_LABELS[task.status]}</span>
                        {assignee && (
                          <span className="text-xs text-[var(--av-text-muted)] flex items-center gap-0.5">
                            · <User size={10} /> {assignee}
                          </span>
                        )}
                        {projectName && (
                          <span className="text-xs text-[var(--av-text-muted)] flex items-center gap-0.5">
                            · <FolderKanban size={10} /> {projectName}
                          </span>
                        )}
                        {task.due_date && (
                          <span className={`text-xs ${isOverdue ? 'text-[var(--av-danger)] font-medium' : 'text-[var(--av-text-muted)]'}`}>
                            · {isOverdue ? 'Overdue ' : 'Due '}
                            {formatDate(task.due_date)}
                          </span>
                        )}
                        {task.status === 'done' && (
                          <span className={`text-xs px-1.5 py-0.5 rounded-full flex items-center gap-0.5 ${review.cls}`}>
                            <review.icon size={10} /> {review.label}
                          </span>
                        )}
                        {(task.actual_hours || 0) > 0 && (
                          <span className="text-xs text-[var(--av-text-muted)]">· {task.actual_hours}h logged</span>
                        )}
                      </div>
                    </div>
                    <span className={`text-xs px-2 py-0.5 rounded-full shrink-0 ${PRIORITY_COLORS[task.priority]}`}>
                      {task.priority}
                    </span>
                    <button
                      onClick={(e) => {
                        e.stopPropagation()
                        deleteTask(task.id)
                      }}
                      className="opacity-0 group-hover:opacity-100 p-1 hover:bg-[var(--av-danger-soft)] rounded text-[var(--av-danger)] transition shrink-0"
                    >
                      <Trash2 size={14} />
                    </button>
                  </div>
                </div>
              )
            })}
          </div>
        )}
      </div>

      <FeatureSuggestions
        suggestions={[
          { label: 'Chat', path: '/app/chat', description: 'Discuss tasks with team' },
          { label: 'Calendar', path: '/app/calendar', description: 'Schedule deadlines' },
          { label: 'People', path: '/app/people', description: 'Assign team members' },
        ]}
      />

      {selectedTask && (
        <TaskDetail
          task={selectedTask}
          teamMembers={teamMembers}
          memberName={memberName}
          canManage={canManage}
          currentUserId={activeStaffId ?? undefined}
          onClose={() => setSelectedTask(null)}
          onUpdate={(patch) => updateTask(selectedTask.id, patch)}
          onToast={showToast}
          businessId={businessId}
          allTasks={tasks}
          onDependenciesChanged={loadData}
        />
      )}
      {deleteTarget && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/50 p-4" role="presentation" onMouseDown={e => { if (e.target === e.currentTarget && !deleting) setDeleteTarget(null) }}>
          <div role="dialog" aria-modal="true" aria-labelledby="delete-task-title" className="w-full max-w-md rounded-2xl bg-[var(--av-surface-elevated)] p-6 shadow-xl">
            <h2 id="delete-task-title" className="text-lg font-semibold text-[var(--av-text)]">Delete task?</h2>
            <p className="mt-2 text-sm text-[var(--av-text-secondary)]">Delete <strong className="text-[var(--av-text)]">{deleteTarget.title}</strong>? This removes the task from the active workspace and cannot be undone.</p>
            <div className="mt-5 flex justify-end gap-3">
              <button type="button" onClick={() => setDeleteTarget(null)} disabled={deleting} className="rounded-xl border border-[var(--av-border)] px-4 py-2 text-sm font-medium disabled:opacity-50">Keep task</button>
              <button type="button" onClick={() => void confirmDeleteTask()} disabled={deleting} className="rounded-xl bg-[var(--av-danger)] px-4 py-2 text-sm font-medium text-white disabled:opacity-50">{deleting ? 'Deleting…' : 'Delete task'}</button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}

/* ============================================================
   TaskDetail — follow-up comments, time logs, review feedback
   ============================================================ */

function TaskDetail({
  task,
  memberName,
  canManage,
  currentUserId,
  onClose,
  onUpdate,
  onToast,
  businessId,
  allTasks,
  onDependenciesChanged,
}: {
  task: Task
  teamMembers: Staff[]
  memberName: (id?: string | null) => string | null
  canManage: boolean
  currentUserId?: string
  onClose: () => void
  onUpdate: (patch: Partial<Task>) => void
  onToast: (msg: string, type?: 'success' | 'error' | 'info') => void
  businessId?: string
  allTasks: Task[]
  onDependenciesChanged: () => Promise<void>
}) {
  const [comments, setComments] = useState<TaskComment[]>([])
  const [timeLogs, setTimeLogs] = useState<TimeLog[]>([])
  const [newComment, setNewComment] = useState('')
  const [logHours, setLogHours] = useState('')
  const [logNote, setLogNote] = useState('')
  const [reviewComment, setReviewComment] = useState('')
  const [tab, setTab] = useState<'comments' | 'time' | 'review' | 'dependencies'>('comments')
  const [prerequisiteId, setPrerequisiteId] = useState('')
  const [dependencyRows, setDependencyRows] = useState<Array<{ id: string; prerequisite_id: string; satisfied: boolean }>>([])

  useEffect(() => {
    const load = async () => {
      try {
        const [cRes, tRes, dRes] = await Promise.all([
          supabase
            .from('task_comments')
            .select('id, body, author_id, created_at')
            .eq('task_id', task.id)
            .order('created_at', { ascending: true }),
          supabase
            .from('task_time_logs')
            .select('id, hours, note, staff_id, logged_at')
            .eq('task_id', task.id)
            .order('logged_at', { ascending: false }),
          supabase
            .from('work_dependencies')
            .select('id, prerequisite_id, satisfied')
            .eq('dependent_type', 'task')
            .eq('dependent_id', task.id)
            .eq('prerequisite_type', 'task'),
        ])
        setComments((cRes.data as TaskComment[]) || [])
        setTimeLogs((tRes.data as TimeLog[]) || [])
        setDependencyRows((dRes.data as typeof dependencyRows) || [])
      } catch (error) {
        console.warn('Could not load task detail:', (error as any)?.message)
      }
    }
    load()
  }, [task.id])

  const addComment = async () => {
    if (!newComment.trim() || !businessId || !currentUserId) return
    const payload = {
      task_id: task.id,
      business_id: businessId,
      author_id: currentUserId,
      body: newComment.trim(),
    }
    try {
      const { data, error } = await supabase
        .from('task_comments')
        .insert(payload)
        .select('id, body, author_id, created_at')
        .single()
      if (error) throw error
      setComments((prev) => [...prev, data as TaskComment])
      setNewComment('')
    } catch (error) {
      onToast('Could not post comment', 'error')
      console.warn((error as any)?.message)
    }
  }

  const logTime = async () => {
    const hours = parseFloat(logHours)
    if (!hours || hours <= 0 || !businessId || !currentUserId) return
    const payload = {
      task_id: task.id,
      business_id: businessId,
      staff_id: currentUserId,
      hours,
      note: logNote.trim() || null,
    }
    try {
      const { data, error } = await supabase
        .from('task_time_logs')
        .insert(payload)
        .select('id, hours, note, staff_id, logged_at')
        .single()
      if (error) throw error
      setTimeLogs((prev) => [data as TimeLog, ...prev])
      setLogHours('')
      setLogNote('')
      onUpdate({ actual_hours: (task.actual_hours || 0) + hours })
      onToast(`${hours}h logged`, 'success')
    } catch (error) {
      onToast('Could not log time', 'error')
      console.warn((error as any)?.message)
    }
  }

  const reviewTask = (status: 'satisfactory' | 'needs_rework') => {
    if (!currentUserId) return
    const patch: Partial<Task> = {
      review_status: status,
      review_comment: reviewComment.trim() || null,
      reviewed_by: currentUserId,
      reviewed_at: new Date().toISOString(),
    }
    if (status === 'needs_rework') patch.status = 'in_progress'
    onUpdate(patch)
    setReviewComment('')
    onToast(
      status === 'satisfactory' ? 'Marked satisfactory' : 'Sent back for rework',
      status === 'satisfactory' ? 'success' : 'info',
    )
  }

  const totalLogged = timeLogs.reduce((s, t) => s + t.hours, 0)
  const prerequisiteTasks = dependencyRows.map((d) => allTasks.find((t) => t.id === d.prerequisite_id)).filter(Boolean) as Task[]
  const candidatePrerequisites = allTasks.filter((t) => t.id !== task.id && !dependencyRows.some((d) => d.prerequisite_id === t.id))
  const addDependency = async () => {
    if (!prerequisiteId || !businessId) return
    const prerequisite = allTasks.find((t) => t.id === prerequisiteId)
    if (!prerequisite) return
    try {
      const { data, error } = await supabase.from('work_dependencies').insert({ business_id: businessId, dependent_type: 'task', dependent_id: task.id, prerequisite_type: 'task', prerequisite_id: prerequisite.id, satisfied: prerequisite.status === 'done' }).select('id, prerequisite_id, satisfied').single()
      if (error) throw error
      setDependencyRows((prev) => [...prev, data as typeof dependencyRows[number]])
      setPrerequisiteId('')
      await onDependenciesChanged()
      onToast('Prerequisite added', 'success')
    } catch (error) { onToast('Could not add prerequisite', 'error') }
  }
  const removeDependency = async (id: string) => {
    try {
      const { error } = await supabase.from('work_dependencies').delete().eq('id', id).eq('business_id', businessId!)
      if (error) throw error
      setDependencyRows((prev) => prev.filter((d) => d.id !== id))
      await onDependenciesChanged()
      onToast('Prerequisite removed', 'info')
    } catch (error) { onToast('Could not remove prerequisite', 'error') }
  }

  return (
    <div className="fixed inset-0 z-50 flex items-end sm:items-center justify-center bg-black/40" onClick={onClose}>
      <div
        className="bg-[var(--av-surface-elevated)] w-full sm:max-w-lg sm:rounded-2xl max-h-[90vh] overflow-hidden flex flex-col"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between p-4 border-b border-[var(--av-border)]">
          <div className="min-w-0">
            <p className="font-semibold text-[var(--av-text)] truncate">{task.title}</p>
            <p className="text-xs text-[var(--av-text-muted)] mt-0.5">
              {STATUS_LABELS[task.status]} · {task.priority}
            </p>
          </div>
          <button onClick={onClose} className="p-1 hover:bg-[var(--av-surface-2)] rounded text-[var(--av-text-muted)]">
            <X size={18} />
          </button>
        </div>

        <div className="overflow-y-auto p-4 space-y-4 flex-1">
          {task.description && <p className="text-sm text-[var(--av-text-muted)]">{task.description}</p>}

          <div className="grid grid-cols-2 gap-3 text-sm">
            <div>
              <p className="text-xs text-[var(--av-text-muted)] mb-0.5">Assignee</p>
              <p className="text-[var(--av-text)]">{memberName(task.assignee_id) || 'Unassigned'}</p>
            </div>
            <div>
              <p className="text-xs text-[var(--av-text-muted)] mb-0.5">Due date</p>
              <p className="text-[var(--av-text)]">
                {task.due_date ? formatDate(task.due_date) : '—'}
              </p>
            </div>
            <div>
              <p className="text-xs text-[var(--av-text-muted)] mb-0.5">Estimated</p>
              <p className="text-[var(--av-text)]">{task.estimated_hours ? `${task.estimated_hours}h` : '—'}</p>
            </div>
            <div>
              <p className="text-xs text-[var(--av-text-muted)] mb-0.5">Logged</p>
              <p className="text-[var(--av-text)]">{totalLogged}h</p>
            </div>
          </div>

          <div className="flex gap-1 border-b border-[var(--av-border)]">
            {(
              [
                { k: 'comments', label: 'Follow-ups', icon: MessageSquare, count: comments.length },
                { k: 'time', label: 'Time', icon: Timer, count: timeLogs.length },
                { k: 'review', label: 'Review', icon: CheckCircle2 },
                { k: 'dependencies', label: 'Dependencies', icon: GitBranch, count: dependencyRows.length },
              ] as const
            ).map((t) => (
              <button
                key={t.k}
                onClick={() => setTab(t.k)}
                className={`flex items-center gap-1.5 px-3 py-2 text-sm border-b-2 transition ${
                  tab === t.k
                    ? 'border-[var(--av-primary)] text-[var(--av-text)]'
                    : 'border-transparent text-[var(--av-text-muted)]'
                }`}
              >
                <t.icon size={14} /> {t.label}
                {'count' in t && t.count ? (
                  <span className="text-xs bg-black/10 rounded-full px-1.5">{t.count}</span>
                ) : null}
              </button>
            ))}
          </div>

          {tab === 'comments' && (
            <div className="space-y-3">
              {comments.length === 0 && (
                <p className="text-sm text-[var(--av-text-muted)] text-center py-4">No follow-ups yet</p>
              )}
              {comments.map((c) => (
                <div key={c.id} className="bg-[var(--av-surface-2)] rounded-lg p-3">
                  <div className="flex items-center justify-between mb-1">
                    <span className="text-xs font-medium text-[var(--av-text-muted)]">
                      {memberName(c.author_id) || 'Someone'}
                    </span>
                    <span className="text-xs text-[var(--av-text-muted)]">
                      {formatDateTime(c.created_at)}
                    </span>
                  </div>
                  <p className="text-sm text-[var(--av-text)] whitespace-pre-wrap">{c.body}</p>
                </div>
              ))}
              <div className="flex gap-2">
                <input
                  value={newComment}
                  onChange={(e) => setNewComment(e.target.value)}
                  onKeyDown={(e) => e.key === 'Enter' && addComment()}
                  placeholder="Add a follow-up comment..."
                  className="flex-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
                />
                <button
                  onClick={addComment}
                  disabled={!newComment.trim()}
                  className="px-3 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50"
                >
                  Send
                </button>
              </div>
            </div>
          )}

          {tab === 'time' && (
            <div className="space-y-3">
              <div className="flex gap-2">
                <input
                  type="number"
                  min="0"
                  step="0.5"
                  value={logHours}
                  onChange={(e) => setLogHours(e.target.value)}
                  placeholder="Hours"
                  className="w-24 rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
                />
                <input
                  value={logNote}
                  onChange={(e) => setLogNote(e.target.value)}
                  placeholder="What did you work on? (optional)"
                  className="flex-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
                />
                <button
                  onClick={logTime}
                  disabled={!logHours}
                  className="px-3 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50"
                >
                  Log
                </button>
              </div>
              {timeLogs.length === 0 ? (
                <p className="text-sm text-[var(--av-text-muted)] text-center py-4">No time logged yet</p>
              ) : (
                timeLogs.map((t) => (
                  <div
                    key={t.id}
                    className="flex items-center justify-between bg-[var(--av-surface-2)] rounded-lg p-3"
                  >
                    <div>
                      <p className="text-sm text-[var(--av-text)]">
                        <b>{t.hours}h</b> {t.note && <span className="text-[var(--av-text-muted)]">— {t.note}</span>}
                      </p>
                      <p className="text-xs text-[var(--av-text-muted)]">
                        {memberName(t.staff_id) || 'Someone'} · {formatDateTime(t.logged_at)}
                      </p>
                    </div>
                  </div>
                ))
              )}
              {(task.estimated_hours || 0) > 0 && (
                <div className="text-xs text-[var(--av-text-muted)]">
                  {totalLogged}h logged of {task.estimated_hours}h estimated
                  {totalLogged > (task.estimated_hours || 0) && (
                    <span className="text-[var(--av-warning)]"> · over estimate</span>
                  )}
                </div>
              )}
            </div>
          )}

          {tab === 'dependencies' && (
            <div className="space-y-3">
              <p className="text-sm text-[var(--av-text-muted)]">Prerequisites must be completed before this task is considered ready.</p>
              {prerequisiteTasks.length === 0 ? <p className="text-sm text-[var(--av-text-muted)] text-center py-3">No prerequisites yet.</p> : prerequisiteTasks.map((p) => {
                const row = dependencyRows.find((d) => d.prerequisite_id === p.id)!
                return <div key={row.id} className="flex items-center justify-between rounded-lg bg-[var(--av-surface-2)] p-3"><div><p className="text-sm font-medium text-[var(--av-text)]">{p.title}</p><p className="text-xs text-[var(--av-text-muted)]">{p.status === 'done' ? 'Completed' : 'Not completed'}</p></div><button onClick={() => removeDependency(row.id)} className="text-xs text-[var(--av-danger)]">Remove</button></div>
              })}
              {candidatePrerequisites.length > 0 && <div className="flex gap-2"><select value={prerequisiteId} onChange={(e) => setPrerequisiteId(e.target.value)} className="flex-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-[var(--av-surface-elevated)]"><option value="">Add a prerequisite…</option>{candidatePrerequisites.map((p) => <option key={p.id} value={p.id}>{p.title}</option>)}</select><button onClick={addDependency} disabled={!prerequisiteId} className="px-3 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50">Add</button></div>}
            </div>
          )}

          {tab === 'review' && (
            <div className="space-y-3">
              {!canManage ? (
                <p className="text-sm text-[var(--av-text-muted)]">
                  Only team leads and managers can review completed work.
                </p>
              ) : task.status !== 'done' ? (
                <p className="text-sm text-[var(--av-text-muted)]">Mark the task as done before reviewing it.</p>
              ) : (
                <>
                  <div
                    className={`p-3 rounded-lg flex items-center gap-2 ${REVIEW_BADGE[task.review_status || 'pending'].cls}`}
                  >
                    <CheckCircle2 size={16} />
                    <span className="text-sm font-medium">
                      Current status: {REVIEW_BADGE[task.review_status || 'pending'].label}
                    </span>
                  </div>
                  {task.review_comment && (
                    <div className="bg-[var(--av-surface-2)] rounded-lg p-3">
                      <p className="text-xs text-[var(--av-text-muted)] mb-1">Review feedback</p>
                      <p className="text-sm text-[var(--av-text)]">{task.review_comment}</p>
                    </div>
                  )}
                  <textarea
                    value={reviewComment}
                    onChange={(e) => setReviewComment(e.target.value)}
                    placeholder="Review feedback (e.g. 'Good work' or 'Please redo the calculations...')"
                    rows={3}
                    className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm resize-none"
                  />
                  <div className="flex gap-2">
                    <button
                      onClick={() => reviewTask('satisfactory')}
                      className="flex-1 px-4 py-2 rounded-lg bg-[var(--av-success)] text-white text-sm hover:bg-green-700"
                    >
                      <CheckCircle2 size={14} className="inline mr-1" /> Satisfactory
                    </button>
                    <button
                      onClick={() => reviewTask('needs_rework')}
                      className="flex-1 px-4 py-2 rounded-lg bg-[var(--av-danger)] text-white text-sm hover:bg-red-700"
                    >
                      <AlertCircle size={14} className="inline mr-1" /> Needs Rework
                    </button>
                  </div>
                  <p className="text-xs text-[var(--av-text-muted)]">
                    'Needs Rework' sends the task back to In Progress so the assignee can act on your
                    feedback.
                  </p>
                </>
              )}
            </div>
          )}
        </div>
      </div>
    </div>
  )
}
