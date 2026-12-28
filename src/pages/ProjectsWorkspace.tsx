import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  CalendarDays,
  CheckCircle2,
  Circle,
  Clock3,
  LayoutGrid,
  List,
  Plus,
  Search,
  Target,
  X,
} from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import AvenizeState from '../components/AvenizeState'
import { AvenizeOverlay } from '../components/ui'

type ProjectStatus = 'active' | 'on_hold' | 'done' | 'cancelled'
type TaskStatus = 'todo' | 'in_progress' | 'done'

type Project = {
  id: string
  name: string
  description: string | null
  status: ProjectStatus
  owner_id: string | null
  due_date: string | null
  created_at: string
  updated_at?: string
}

type ProjectTask = {
  id: string
  title: string
  description: string | null
  status: TaskStatus
  priority: 'low' | 'medium' | 'high' | 'urgent'
  due_date: string | null
  project_id: string | null
  assignee_id: string | null
  actual_hours?: number | null
  estimated_hours?: number | null
  review_status?: 'pending' | 'satisfactory' | 'needs_rework' | null
  review_comment?: string | null
  reviewed_by?: string | null
  reviewed_at?: string | null
}

type TaskComment = { id: string; task_id: string; business_id: string; author_id: string | null; body: string; created_at: string }
type TaskTimeLog = { id: string; task_id: string; business_id: string; staff_id: string | null; hours: number; note: string | null; logged_at: string }

type TaskDependency = {
  id: string
  dependent_type: string
  dependent_id: string
  prerequisite_type: string
  prerequisite_id: string
  satisfied: boolean
}

type TeamMember = {
  id: string
  name: string | null
  full_name: string | null
}

const PROJECT_STATUSES: { value: ProjectStatus; label: string }[] = [
  { value: 'active', label: 'In progress' },
  { value: 'on_hold', label: 'On hold' },
  { value: 'done', label: 'Completed' },
  { value: 'cancelled', label: 'Cancelled' },
]

const TASK_STATUSES: { value: TaskStatus; label: string }[] = [
  { value: 'todo', label: 'To do' },
  { value: 'in_progress', label: 'In progress' },
  { value: 'done', label: 'Done' },
]

const statusTone: Record<ProjectStatus, string> = {
  active: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  on_hold: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  done: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  cancelled: 'bg-[var(--av-surface-3)] text-[var(--av-text-secondary)]',
}

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
const TODAY = (() => {
  const now = new Date()
  return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`
})()

const formatDate = (value: string | null) => {
  if (!value) return 'No due date'
  const [year, month, day] = value.split('-').map(Number)
  if (!year || !month || !day || month > 12 || day > 31) return 'No due date'
  return `${day} ${MONTHS[month - 1]} ${year}`
}

const memberLabel = (member?: TeamMember) => member?.full_name || member?.name || 'Unassigned'

export default function ProjectsWorkspace() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const businessId = staff?.business_id

  const [projects, setProjects] = useState<Project[]>([])
  const [tasks, setTasks] = useState<ProjectTask[]>([])
  const [taskDependencies, setTaskDependencies] = useState<TaskDependency[]>([])
  const [taskComments, setTaskComments] = useState<TaskComment[]>([])
  const [taskTimeLogs, setTaskTimeLogs] = useState<TaskTimeLog[]>([])
  const [commentDrafts, setCommentDrafts] = useState<Record<string, string>>({})
  const [timeDrafts, setTimeDrafts] = useState<Record<string, { hours: string; note: string }>>({})
  const [savingCollaboration, setSavingCollaboration] = useState(false)
  const [dependencySelections, setDependencySelections] = useState<Record<string, string>>({})
  const [savingDependency, setSavingDependency] = useState(false)
  const [team, setTeam] = useState<TeamMember[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState(false)
  const [search, setSearch] = useState('')
  const [view, setView] = useState<'board' | 'list'>('board')
  const [statusFilter, setStatusFilter] = useState<ProjectStatus | 'all'>('all')
  const [selectedProjectId, setSelectedProjectId] = useState<string | null>(null)
  const [showCreate, setShowCreate] = useState(false)
  const [saving, setSaving] = useState(false)
  const [projectName, setProjectName] = useState('')
  const [projectDescription, setProjectDescription] = useState('')
  const [projectDueDate, setProjectDueDate] = useState('')
  const [projectOwnerId, setProjectOwnerId] = useState('')
  const [editingProjectId, setEditingProjectId] = useState<string | null>(null)
  const [savingProjectDetails, setSavingProjectDetails] = useState(false)
  const [taskTitle, setTaskTitle] = useState('')
  const [taskDescription, setTaskDescription] = useState('')
  const [editingTaskId, setEditingTaskId] = useState<string | null>(null)
  const [savingTaskDetails, setSavingTaskDetails] = useState(false)
  const [reviewDrafts, setReviewDrafts] = useState<Record<string, string>>({})
  const [savingReviewId, setSavingReviewId] = useState<string | null>(null)
  const [taskAssigneeId, setTaskAssigneeId] = useState('')
  const [taskDueDate, setTaskDueDate] = useState('')
  const [taskPriority, setTaskPriority] = useState<ProjectTask['priority']>('medium')
  const [creatingTask, setCreatingTask] = useState(false)

  const load = useCallback(async () => {
    if (!businessId) {
      setProjects([])
      setTasks([])
      setTaskDependencies([])
      setTaskComments([])
      setTaskTimeLogs([])
      setTeam([])
      setLoading(false)
      return
    }

    setLoading(true)
    setLoadError(false)
    try {
      const [projectsResult, tasksResult, dependenciesResult, commentsResult, timeLogsResult, teamResult] = await Promise.all([
        supabase
          .from('projects')
          .select('id,name,description,status,owner_id,due_date,created_at,updated_at')
          .eq('business_id', businessId)
          .order('created_at', { ascending: false }),
        supabase
          .from('tasks')
          .select('id,title,description,status,priority,due_date,project_id,assignee_id,actual_hours,estimated_hours,review_status,review_comment,reviewed_by,reviewed_at')
          .eq('business_id', businessId)
          .not('project_id', 'is', null)
          .order('created_at', { ascending: false }),
        supabase
          .from('work_dependencies')
          .select('id,dependent_type,dependent_id,prerequisite_type,prerequisite_id,satisfied')
          .eq('business_id', businessId)
          .eq('dependent_type', 'task')
          .eq('prerequisite_type', 'task'),
        supabase
          .from('task_comments')
          .select('id,task_id,business_id,author_id,body,created_at')
          .eq('business_id', businessId)
          .order('created_at', { ascending: false }),
        supabase
          .from('task_time_logs')
          .select('id,task_id,business_id,staff_id,hours,note,logged_at')
          .eq('business_id', businessId)
          .order('logged_at', { ascending: false }),
        supabase
          .from('staff')
          .select('id,name,full_name')
          .eq('business_id', businessId)
          .eq('active', true)
          .order('name'),
      ])

      if (projectsResult.error) throw projectsResult.error
      if (tasksResult.error) throw tasksResult.error

      setProjects((projectsResult.data ?? []) as Project[])
      setTasks((tasksResult.data ?? []) as ProjectTask[])
      if (dependenciesResult.error) {
        console.warn('Project task dependencies are unavailable:', dependenciesResult.error)
        setTaskDependencies([])
      } else {
        setTaskDependencies((dependenciesResult.data ?? []) as TaskDependency[])
      }
      setTaskComments(commentsResult.error ? [] : ((commentsResult.data ?? []) as TaskComment[]))
      if (commentsResult.error) console.warn('Project task comments are unavailable:', commentsResult.error)
      setTaskTimeLogs(timeLogsResult.error ? [] : ((timeLogsResult.data ?? []) as TaskTimeLog[]))
      if (timeLogsResult.error) console.warn('Project task time logs are unavailable:', timeLogsResult.error)
      setTeam(teamResult.error ? [] : ((teamResult.data ?? []) as TeamMember[]))
    } catch (error) {
      console.error('Projects workspace could not load:', error)
      setLoadError(true)
    } finally {
      setLoading(false)
    }
  }, [businessId])

  useEffect(() => {
    void load()
  }, [load])

  const filteredProjects = useMemo(() => {
    const query = search.trim().toLowerCase()
    return projects.filter((project) => {
      if (statusFilter !== 'all' && project.status !== statusFilter) return false
      if (!query) return true
      return project.name.toLowerCase().includes(query) || (project.description ?? '').toLowerCase().includes(query)
    })
  }, [projects, search, statusFilter])

  const taskCounts = useMemo(() => {
    const counts = new Map<string, { total: number; done: number }>()
    for (const task of tasks) {
      if (!task.project_id) continue
      const current = counts.get(task.project_id) ?? { total: 0, done: 0 }
      current.total += 1
      if (task.status === 'done') current.done += 1
      counts.set(task.project_id, current)
    }
    return counts
  }, [tasks])

  const selectedProject = projects.find((project) => project.id === selectedProjectId) ?? null
  const selectedTasks = selectedProject ? tasks.filter((task) => task.project_id === selectedProject.id) : []
  const memberById = useMemo(() => new Map(team.map((member) => [member.id, member])), [team])

  const stats = {
    total: projects.length,
    active: projects.filter((project) => project.status === 'active').length,
    completed: projects.filter((project) => project.status === 'done').length,
    overdue: projects.filter((project) => project.due_date && project.due_date < TODAY && project.status === 'active').length,
  }

  const saveProjectDetails = async () => {
    if (!businessId || !selectedProject || !projectName.trim()) {
      showToast('A project name is required', 'error')
      return
    }
    if (projectOwnerId && !team.some((member) => member.id === projectOwnerId)) {
      showToast('Choose an active team member as project owner', 'error')
      return
    }

    setSavingProjectDetails(true)
    const { data, error } = await supabase
      .from('projects')
      .update({
        name: projectName.trim(),
        description: projectDescription.trim() || null,
        due_date: projectDueDate || null,
        owner_id: projectOwnerId || null,
      })
      .eq('id', selectedProject.id)
      .eq('business_id', businessId)
      .select('id')
      .maybeSingle()
    setSavingProjectDetails(false)

    if (error || !data) {
      console.error('Project details update failed:', error ?? 'No tenant-scoped project row was updated')
      showToast('Project details could not be saved', 'error')
      return
    }

    setProjects((current) => current.map((project) => project.id === selectedProject.id
      ? { ...project, name: projectName.trim(), description: projectDescription.trim() || null, due_date: projectDueDate || null, owner_id: projectOwnerId || null }
      : project))
    setEditingProjectId(null)
    showToast('Project details saved', 'success')
  }

  const startEditingProject = () => {
    if (!selectedProject) return
    setProjectName(selectedProject.name)
    setProjectDescription(selectedProject.description ?? '')
    setProjectDueDate(selectedProject.due_date ?? '')
    setProjectOwnerId(selectedProject.owner_id ?? '')
    setEditingProjectId(selectedProject.id)
  }

  const cancelEditingProject = () => {
    setEditingProjectId(null)
  }

  const createProject = async () => {
    if (!businessId || !projectName.trim()) {
      showToast('Give the project a name first', 'error')
      return
    }

    setSaving(true)
    const { data, error } = await supabase
      .from('projects')
      .insert({
        business_id: businessId,
        name: projectName.trim(),
        description: projectDescription.trim() || null,
        status: 'active',
        owner_id: staff?.id ?? null,
        due_date: projectDueDate || null,
      })
      .select('id,name,description,status,owner_id,due_date,created_at,updated_at')
      .single()

    setSaving(false)
    if (error) {
      console.error('Project creation failed:', error)
      showToast('Project could not be created', 'error')
      return
    }

    setProjects((current) => [data as Project, ...current])
    setSelectedProjectId(data.id)
    setProjectName('')
    setProjectDescription('')
    setProjectDueDate('')
    setShowCreate(false)
    showToast('Project created', 'success')
  }

  const updateProjectStatus = async (project: Project, status: ProjectStatus) => {
    if (!businessId || project.status === status) return
    const { data, error } = await supabase
      .from('projects')
      .update({ status })
      .eq('id', project.id)
      .eq('business_id', businessId)
      .select('id')
      .maybeSingle()

    if (error || !data) {
      console.error('Project status update failed:', error ?? 'No tenant-scoped project row was updated')
      showToast('Project status could not be updated', 'error')
      return
    }

    setProjects((current) => current.map((item) => item.id === project.id ? { ...item, status } : item))
    showToast('Project status updated', 'success')
  }

  const createTask = async () => {
    if (!businessId || !staff?.id || !selectedProject || !taskTitle.trim()) return
    if (taskAssigneeId && !team.some((member) => member.id === taskAssigneeId)) {
      showToast('Choose an active team member as task assignee', 'error')
      return
    }
    setCreatingTask(true)
    const { data, error } = await supabase
      .from('tasks')
      .insert({
        business_id: businessId,
        project_id: selectedProject.id,
        title: taskTitle.trim(),
        description: taskDescription.trim() || null,
        status: 'todo',
        priority: taskPriority,
        assignee_id: taskAssigneeId || null,
        due_date: taskDueDate || null,
        created_by: staff.id,
      })
      .select('id,title,description,status,priority,due_date,project_id,assignee_id,review_status,review_comment,reviewed_by,reviewed_at')
      .single()
    setCreatingTask(false)

    if (error) {
      console.error('Project task creation failed:', error)
      showToast('Task could not be added to this project', 'error')
      return
    }

    setTasks((current) => [data as ProjectTask, ...current])
    setTaskTitle('')
    setTaskDescription('')
    setTaskAssigneeId('')
    setTaskDueDate('')
    setTaskPriority('medium')
    showToast('Task added to project', 'success')
  }

  const startEditingTask = (task: ProjectTask) => {
    setEditingTaskId(task.id)
    setTaskTitle(task.title)
    setTaskDescription(task.description ?? '')
    setTaskAssigneeId(task.assignee_id ?? '')
    setTaskDueDate(task.due_date ?? '')
    setTaskPriority(task.priority)
  }

  const cancelEditingTask = () => {
    setEditingTaskId(null)
    setTaskTitle('')
    setTaskDescription('')
    setTaskAssigneeId('')
    setTaskDueDate('')
    setTaskPriority('medium')
  }

  const saveTaskDetails = async (task: ProjectTask) => {
    if (!businessId || !taskTitle.trim()) {
      showToast('A task title is required', 'error')
      return
    }
    if (taskAssigneeId && !team.some((member) => member.id === taskAssigneeId)) {
      showToast('Choose an active team member as task assignee', 'error')
      return
    }

    setSavingTaskDetails(true)
    const { data, error } = await supabase
      .from('tasks')
      .update({
        title: taskTitle.trim(),
        description: taskDescription.trim() || null,
        assignee_id: taskAssigneeId || null,
        due_date: taskDueDate || null,
        priority: taskPriority,
      })
      .eq('id', task.id)
      .eq('business_id', businessId)
      .eq('project_id', selectedProject?.id ?? '')
      .select('id')
      .maybeSingle()
    setSavingTaskDetails(false)

    if (error || !data) {
      console.error('Project task details update failed:', error ?? 'No tenant-scoped project task row was updated')
      showToast('Task details could not be saved', 'error')
      return
    }

    setTasks((current) => current.map((item) => item.id === task.id
      ? { ...item, title: taskTitle.trim(), description: taskDescription.trim() || null, assignee_id: taskAssigneeId || null, due_date: taskDueDate || null, priority: taskPriority }
      : item))
    cancelEditingTask()
    showToast('Task details saved', 'success')
  }

  const addTaskComment = async (task: ProjectTask) => {
    if (!businessId || !staff?.id) return
    const body = (commentDrafts[task.id] ?? '').trim()
    if (!body) return
    setSavingCollaboration(true)
    const { data, error } = await supabase
      .from('task_comments')
      .insert({ task_id: task.id, business_id: businessId, author_id: staff.id, body })
      .select('id,task_id,business_id,author_id,body,created_at')
      .single()
    setSavingCollaboration(false)
    if (error || !data) {
      console.error('Project task comment could not be saved:', error)
      showToast('Comment could not be added', 'error')
      return
    }
    setTaskComments((current) => [data as TaskComment, ...current])
    setCommentDrafts((current) => ({ ...current, [task.id]: '' }))
    showToast('Comment added', 'success')
  }

  const addTaskTimeLog = async (task: ProjectTask) => {
    if (!businessId || !staff?.id) return
    const draft = timeDrafts[task.id] ?? { hours: '', note: '' }
    const hours = Number(draft.hours)
    if (!Number.isFinite(hours) || hours <= 0 || hours > 9999.99) {
      showToast('Enter a valid number of hours greater than zero', 'error')
      return
    }
    setSavingCollaboration(true)
    const { data, error } = await supabase
      .from('task_time_logs')
      .insert({ task_id: task.id, business_id: businessId, staff_id: staff.id, hours, note: draft.note.trim() || null })
      .select('id,task_id,business_id,staff_id,hours,note,logged_at')
      .single()
    setSavingCollaboration(false)
    if (error || !data) {
      console.error('Project task time log could not be saved:', error)
      showToast('Time entry could not be added', 'error')
      return
    }
    setTaskTimeLogs((current) => [data as TaskTimeLog, ...current])
    setTasks((current) => current.map((item) => item.id === task.id ? { ...item, actual_hours: Number(item.actual_hours ?? 0) + hours } : item))
    setTimeDrafts((current) => ({ ...current, [task.id]: { hours: '', note: '' } }))
    showToast('Time logged', 'success')
  }

  const addTaskDependency = async (task: ProjectTask) => {
    if (!businessId || !selectedProject) return
    const prerequisiteId = dependencySelections[task.id]
    if (!prerequisiteId || prerequisiteId === task.id) {
      showToast('Choose another task as the prerequisite', 'error')
      return
    }
    const prerequisite = selectedTasks.find((item) => item.id === prerequisiteId)
    if (!prerequisite) {
      showToast('The prerequisite must belong to this project', 'error')
      return
    }
    if (taskDependencies.some((item) => item.dependent_id === task.id && item.prerequisite_id === prerequisiteId)) {
      showToast('That dependency already exists', 'error')
      return
    }

    // A -> B means A waits for B. Reject the edge if B already reaches A.
    const visited = new Set<string>()
    const pending = [prerequisiteId]
    while (pending.length) {
      const current = pending.pop()!
      if (current === task.id) {
        showToast('That dependency would create a cycle', 'error')
        return
      }
      if (visited.has(current)) continue
      visited.add(current)
      taskDependencies.filter((item) => item.dependent_id === current).forEach((item) => pending.push(item.prerequisite_id))
    }

    setSavingDependency(true)
    const { data, error } = await supabase
      .from('work_dependencies')
      .insert({
        business_id: businessId,
        dependent_type: 'task',
        dependent_id: task.id,
        prerequisite_type: 'task',
        prerequisite_id: prerequisiteId,
        satisfied: prerequisite.status === 'done',
      })
      .select('id,dependent_type,dependent_id,prerequisite_type,prerequisite_id,satisfied')
      .single()
    setSavingDependency(false)

    if (error || !data) {
      console.error('Project task dependency could not be added:', error)
      showToast('Dependency could not be added', 'error')
      return
    }
    setTaskDependencies((current) => [...current, data as TaskDependency])
    setDependencySelections((current) => ({ ...current, [task.id]: '' }))
    showToast('Task dependency added', 'success')
  }

  const markDependencySatisfied = async (dependency: TaskDependency) => {
    if (!businessId || dependency.satisfied) return
    const { data, error } = await supabase
      .from('work_dependencies')
      .update({ satisfied: true })
      .eq('id', dependency.id)
      .eq('business_id', businessId)
      .eq('dependent_type', 'task')
      .eq('prerequisite_type', 'task')
      .select('id')
      .maybeSingle()

    if (error || !data) {
      console.error('Project task dependency update failed:', error ?? 'No tenant-scoped dependency row was updated')
      showToast('Dependency could not be updated', 'error')
      return
    }
    setTaskDependencies((current) => current.map((item) => item.id === dependency.id ? { ...item, satisfied: true } : item))
    showToast('Dependency marked as satisfied', 'success')
  }

  const updateTaskStatus = async (task: ProjectTask, status: TaskStatus) => {
    if (!businessId || task.status === status) return
    const { data, error } = await supabase
      .from('tasks')
      .update(status === 'done'
        ? { status }
        : { status, review_status: 'pending', review_comment: null, reviewed_by: null, reviewed_at: null })
      .eq('id', task.id)
      .eq('business_id', businessId)
      .select('id')
      .maybeSingle()

    if (error || !data) {
      console.error('Project task update failed:', error ?? 'No tenant-scoped task row was updated')
      showToast('Task status could not be updated', 'error')
      return
    }
    setTasks((current) => current.map((item) => item.id === task.id ? {
      ...item,
      status,
      ...(status === 'done' ? {} : { review_status: 'pending', review_comment: null, reviewed_by: null, reviewed_at: null }),
    } : item))

    const { data: dependencyRows, error: dependencyError } = await supabase
      .from('work_dependencies')
      .update({ satisfied: status === 'done' })
      .eq('business_id', businessId)
      .eq('dependent_type', 'task')
      .eq('prerequisite_type', 'task')
      .eq('prerequisite_id', task.id)
      .select('id')
    if (dependencyError) {
      console.warn('Task status saved, but dependent blocker state could not be synchronized:', dependencyError)
      return
    }
    if (dependencyRows?.length) {
      setTaskDependencies((current) => current.map((item) => item.prerequisite_id === task.id ? { ...item, satisfied: status === 'done' } : item))
    }
  }

  const canReviewTasks = ['owner', 'admin', 'manager', 'team_lead'].includes(staff?.active_role ?? staff?.role ?? 'staff')

  const reviewTask = async (task: ProjectTask, decision: 'satisfactory' | 'needs_rework') => {
    if (!businessId || !staff?.id || !canReviewTasks || !selectedProject) return
    const reviewComment = (reviewDrafts[task.id] ?? '').trim()
    if (decision === 'needs_rework' && !reviewComment) {
      showToast('Add feedback explaining what needs rework', 'error')
      return
    }

    setSavingReviewId(task.id)
    const reviewedAt = new Date().toISOString()
    const nextStatus: TaskStatus = decision === 'needs_rework' ? 'in_progress' : task.status
    const { data, error } = await supabase
      .from('tasks')
      .update({
        status: nextStatus,
        review_status: decision,
        review_comment: reviewComment || null,
        reviewed_by: staff.id,
        reviewed_at: reviewedAt,
      })
      .eq('id', task.id)
      .eq('business_id', businessId)
      .eq('project_id', selectedProject.id)
      .select('id')
      .maybeSingle()
    setSavingReviewId(null)

    if (error || !data) {
      console.error('Project task review failed:', error ?? 'No tenant-scoped task row was reviewed')
      showToast('Task review could not be saved', 'error')
      return
    }

    setTasks((current) => current.map((item) => item.id === task.id ? {
      ...item,
      status: nextStatus,
      review_status: decision,
      review_comment: reviewComment || null,
      reviewed_by: staff.id,
      reviewed_at: reviewedAt,
    } : item))
    setReviewDrafts((current) => ({ ...current, [task.id]: '' }))

    if (decision === 'needs_rework') {
      const { data: dependencyRows, error: dependencyError } = await supabase
        .from('work_dependencies')
        .update({ satisfied: false })
        .eq('business_id', businessId)
        .eq('dependent_type', 'task')
        .eq('prerequisite_type', 'task')
        .eq('prerequisite_id', task.id)
        .select('id')
      if (dependencyError) {
        console.warn('Task review saved, but dependent blockers could not be reopened:', dependencyError)
        showToast('Review saved; dependent blockers need a refresh', 'error')
        return
      }
      if (dependencyRows?.length) {
        setTaskDependencies((current) => current.map((item) => item.prerequisite_id === task.id ? { ...item, satisfied: false } : item))
      }
    }
    showToast(decision === 'satisfactory' ? 'Task approved' : 'Task returned for rework', 'success')
  }

  if (loading) {
    return <AvenizeState kind="loading" title="Loading projects" description="Bringing your projects and linked tasks together." />
  }

  if (loadError) {
    return <AvenizeState kind="error" title="Projects could not be loaded" description="Your existing project and task records have not been changed." action={{ label: 'Try again', onClick: () => void load() }} />
  }

  return (
    <div className="pb-20 space-y-6">
      <header className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
        <div>
          <p className="text-xs font-semibold uppercase tracking-[0.12em] text-[var(--av-text-muted)]">Work and delivery</p>
          <h1 className="mt-1 text-2xl font-semibold tracking-tight text-[var(--av-text)]">Projects</h1>
          <p className="mt-1 text-sm text-[var(--av-text-secondary)]">Bring goals, people and everyday work into one clear view.</p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <Link to="/app/projects/jobs" className="rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm font-medium hover:bg-[var(--av-surface-2)]">Jobs pipeline</Link>
          <Link to="/app/projects/templates" className="rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm font-medium hover:bg-[var(--av-surface-2)]">Templates</Link>
          <button type="button" onClick={() => setShowCreate((value) => !value)} className="inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-[var(--av-primary-contrast)]">
            {showCreate ? <X size={16} /> : <Plus size={16} />}
            {showCreate ? 'Close' : 'New project'}
          </button>
        </div>
      </header>

      <section className="grid grid-cols-2 gap-3 lg:grid-cols-4" aria-label="Project overview">
        {[
          { label: 'All projects', value: stats.total, icon: Target },
          { label: 'In progress', value: stats.active, icon: Clock3 },
          { label: 'Completed', value: stats.completed, icon: CheckCircle2 },
          { label: 'Overdue', value: stats.overdue, icon: CalendarDays },
        ].map((stat) => {
          const Icon = stat.icon
          return <div key={stat.label} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
            <div className="flex items-center justify-between text-[var(--av-text-muted)]"><span className="text-xs">{stat.label}</span><Icon size={16} /></div>
            <p className="mt-2 text-2xl font-semibold tabular-nums text-[var(--av-text)]">{stat.value}</p>
          </div>
        })}
      </section>

      {showCreate && (
        <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4 sm:p-5" aria-label="Create project">
          <div className="grid gap-3 md:grid-cols-2">
            <label className="space-y-1 text-sm font-medium">Project name
              <input value={projectName} onChange={(event) => setProjectName(event.target.value)} maxLength={120} placeholder="e.g. Launch a new service" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm font-normal" />
            </label>
            <label className="space-y-1 text-sm font-medium">Due date
              <input type="date" value={projectDueDate} onChange={(event) => setProjectDueDate(event.target.value)} className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm font-normal" />
            </label>
            <label className="space-y-1 text-sm font-medium md:col-span-2">What does this project need to achieve?
              <textarea value={projectDescription} onChange={(event) => setProjectDescription(event.target.value)} maxLength={2000} rows={2} placeholder="Describe the outcome and why it matters." className="w-full resize-y rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm font-normal" />
            </label>
          </div>
          <div className="mt-4 flex flex-wrap justify-end gap-2">
            <button type="button" onClick={() => setShowCreate(false)} className="rounded-xl border border-[var(--av-border)] px-4 py-2 text-sm">Cancel</button>
            <button type="button" disabled={saving || !projectName.trim()} onClick={() => void createProject()} className="rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-[var(--av-primary-contrast)] disabled:cursor-not-allowed disabled:opacity-50">{saving ? 'Creating…' : 'Create project'}</button>
          </div>
        </section>
      )}

      <section className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="relative min-w-0 flex-1 sm:max-w-md">
          <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" />
          <input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Search projects…" aria-label="Search projects" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] py-2.5 pl-9 pr-3 text-sm" />
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <select aria-label="Filter by status" value={statusFilter} onChange={(event) => setStatusFilter(event.target.value as ProjectStatus | 'all')} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] px-3 py-2.5 text-sm">
            <option value="all">All statuses</option>
            {PROJECT_STATUSES.map((status) => <option key={status.value} value={status.value}>{status.label}</option>)}
          </select>
          <div className="inline-flex rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-1" aria-label="Project view">
            <button type="button" aria-pressed={view === 'board'} onClick={() => setView('board')} className={`rounded-lg p-2 ${view === 'board' ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' : 'text-[var(--av-text-muted)]'}`} aria-label="Board view"><LayoutGrid size={16} /></button>
            <button type="button" aria-pressed={view === 'list'} onClick={() => setView('list')} className={`rounded-lg p-2 ${view === 'list' ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' : 'text-[var(--av-text-muted)]'}`} aria-label="List view"><List size={16} /></button>
          </div>
        </div>
      </section>

      {filteredProjects.length === 0 ? (
        <AvenizeState kind={projects.length ? 'no-results' : 'first-use'} title={projects.length ? 'No matching projects' : 'Your projects start here'} description={projects.length ? 'Try another search or status filter.' : 'Create a project, add its first tasks and keep the outcome in view.'} action={projects.length ? undefined : { label: 'Create a project', onClick: () => setShowCreate(true) }} />
      ) : view === 'board' ? (
        <div className="grid gap-4 xl:grid-cols-4">
          {PROJECT_STATUSES.filter((status) => statusFilter === 'all' || status.value === statusFilter).map((status) => {
            const columnProjects = filteredProjects.filter((project) => project.status === status.value)
            return <section key={status.value} className="min-w-0 rounded-2xl bg-[var(--av-surface-2)] p-3" aria-label={status.label}>
              <div className="mb-3 flex items-center justify-between gap-2 px-1">
                <h2 className="text-sm font-semibold text-[var(--av-text)]">{status.label}</h2>
                <span className="rounded-full bg-[var(--av-surface-elevated)] px-2 py-0.5 text-xs tabular-nums text-[var(--av-text-muted)]">{columnProjects.length}</span>
              </div>
              <div className="space-y-3">
                {columnProjects.map((project) => {
                  const counts = taskCounts.get(project.id) ?? { total: 0, done: 0 }
                  return <button type="button" key={project.id} onClick={() => setSelectedProjectId(project.id)} className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4 text-left shadow-sm transition hover:-translate-y-0.5 hover:shadow-md">
                    <div className="flex items-start justify-between gap-2">
                      <span className="line-clamp-2 text-sm font-semibold text-[var(--av-text)]">{project.name}</span>
                      <span className={`shrink-0 rounded-full px-2 py-1 text-[10px] font-medium ${statusTone[project.status]}`}>{counts.done}/{counts.total} tasks</span>
                    </div>
                    {project.description && <p className="mt-2 line-clamp-2 text-xs text-[var(--av-text-secondary)]">{project.description}</p>}
                    <div className="mt-4 flex items-center justify-between gap-2 text-xs text-[var(--av-text-muted)]">
                      <span>{memberLabel(memberById.get(project.owner_id ?? ''))}</span>
                      <span>{formatDate(project.due_date)}</span>
                    </div>
                  </button>
                })}
                {columnProjects.length === 0 && <p className="rounded-xl border border-dashed border-[var(--av-border)] px-3 py-5 text-center text-xs text-[var(--av-text-muted)]">No projects here yet.</p>}
              </div>
            </section>
          })}
        </div>
      ) : (
        <div className="overflow-hidden rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)]">
          <div className="hidden grid-cols-[minmax(0,2fr)_minmax(120px,1fr)_minmax(120px,1fr)_minmax(120px,1fr)] gap-3 border-b border-[var(--av-border)] bg-[var(--av-surface-2)] px-4 py-3 text-xs font-semibold text-[var(--av-text-muted)] md:grid">
            <span>Project</span><span>Status</span><span>Owner</span><span>Due date</span>
          </div>
          {filteredProjects.map((project) => {
            const counts = taskCounts.get(project.id) ?? { total: 0, done: 0 }
            return <button type="button" key={project.id} onClick={() => setSelectedProjectId(project.id)} className="grid w-full gap-2 border-b border-[var(--av-border)] px-4 py-4 text-left last:border-0 hover:bg-[var(--av-surface-2)] md:grid-cols-[minmax(0,2fr)_minmax(120px,1fr)_minmax(120px,1fr)_minmax(120px,1fr)] md:items-center md:gap-3">
              <span className="min-w-0"><span className="block truncate text-sm font-semibold text-[var(--av-text)]">{project.name}</span><span className="text-xs text-[var(--av-text-muted)]">{counts.done} of {counts.total} tasks complete</span></span>
              <span className={`w-fit rounded-full px-2 py-1 text-xs font-medium ${statusTone[project.status]}`}>{PROJECT_STATUSES.find((item) => item.value === project.status)?.label}</span>
              <span className="text-sm text-[var(--av-text-secondary)]">{memberLabel(memberById.get(project.owner_id ?? ''))}</span>
              <span className="text-sm text-[var(--av-text-secondary)]">{formatDate(project.due_date)}</span>
            </button>
          })}
        </div>
      )}

      {selectedProject && (
        <AvenizeOverlay open onOpenChange={(open) => { if (!open) setSelectedProjectId(null) }} kind="sheet" side="right" ariaLabel={`${selectedProject.name} project details`}>
          <section className="flex h-full w-full flex-col overflow-hidden bg-[var(--av-surface-elevated)] shadow-2xl">
            <header className="flex items-start justify-between gap-3 border-b border-[var(--av-border)] p-5">
              <div className="min-w-0">
                <p className="text-xs font-semibold uppercase tracking-wide text-[var(--av-text-muted)]">Project overview</p>
                <h2 id="project-detail-title" className="mt-1 text-xl font-semibold text-[var(--av-text)]">{selectedProject.name}</h2>
                {selectedProject.description && <p className="mt-2 text-sm text-[var(--av-text-secondary)]">{selectedProject.description}</p>}
              </div>
              <button type="button" onClick={() => setSelectedProjectId(null)} aria-label="Close project details" className="rounded-lg p-2 hover:bg-[var(--av-surface-2)]"><X size={18} /></button>
            </header>
            <div className="min-h-0 flex-1 space-y-5 overflow-y-auto p-5">
              {editingProjectId === selectedProject.id ? (
                <section className="space-y-3 rounded-xl border border-[var(--av-border)] p-3" aria-label="Edit project details">
                  <label className="block space-y-1 text-xs font-medium text-[var(--av-text-secondary)]">Project name
                    <input value={projectName} onChange={(event) => setProjectName(event.target.value)} maxLength={120} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]" />
                  </label>
                  <label className="block space-y-1 text-xs font-medium text-[var(--av-text-secondary)]">Description
                    <textarea value={projectDescription} onChange={(event) => setProjectDescription(event.target.value)} maxLength={2000} rows={3} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]" />
                  </label>
                  <div className="grid grid-cols-2 gap-2">
                    <label className="space-y-1 text-xs font-medium text-[var(--av-text-secondary)]">Project owner
                      <select value={projectOwnerId} onChange={(event) => setProjectOwnerId(event.target.value)} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-2 text-sm text-[var(--av-text)]">
                        <option value="">Unassigned</option>
                        {team.map((member) => <option key={member.id} value={member.id}>{memberLabel(member)}</option>)}
                      </select>
                    </label>
                    <label className="space-y-1 text-xs font-medium text-[var(--av-text-secondary)]">Due date
                      <input type="date" value={projectDueDate} onChange={(event) => setProjectDueDate(event.target.value)} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-2 text-sm text-[var(--av-text)]" />
                    </label>
                  </div>
                  <div className="flex justify-end gap-2">
                    <button type="button" onClick={cancelEditingProject} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs">Cancel</button>
                    <button type="button" disabled={savingProjectDetails || !projectName.trim()} onClick={() => void saveProjectDetails()} className="rounded-lg bg-[var(--av-primary)] px-3 py-2 text-xs font-semibold text-[var(--av-primary-contrast)] disabled:opacity-50">{savingProjectDetails ? 'Saving…' : 'Save details'}</button>
                  </div>
                </section>
              ) : (
                <div className="flex justify-end">
                  <button type="button" onClick={startEditingProject} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs font-medium hover:bg-[var(--av-surface-2)]">Edit project details</button>
                </div>
              )}
              <div className="grid grid-cols-2 gap-3">
                <label className="space-y-1 text-xs font-medium text-[var(--av-text-secondary)]">Project status
                  <select value={selectedProject.status} onChange={(event) => void updateProjectStatus(selectedProject, event.target.value as ProjectStatus)} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]">
                    {PROJECT_STATUSES.map((status) => <option key={status.value} value={status.value}>{status.label}</option>)}
                  </select>
                </label>
                <div className="space-y-1 text-xs font-medium text-[var(--av-text-secondary)]">Due date
                  <p className="rounded-lg bg-[var(--av-surface-2)] px-3 py-2 text-sm text-[var(--av-text)]">{formatDate(selectedProject.due_date)}</p>
                </div>
              </div>
              <section>
                <div className="mb-3 flex items-center justify-between">
                  <h3 className="text-sm font-semibold text-[var(--av-text)]">Tasks</h3>
                  <span className="text-xs text-[var(--av-text-muted)]">{selectedTasks.filter((task) => task.status === 'done').length}/{selectedTasks.length} complete</span>
                </div>
                {editingTaskId === null && <form onSubmit={(event) => { event.preventDefault(); void createTask() }} className="mb-3 grid gap-2 sm:grid-cols-2">
                  <input value={taskTitle} onChange={(event) => setTaskTitle(event.target.value)} maxLength={180} placeholder="Add a task to this project…" aria-label="New project task" className="min-w-0 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm sm:col-span-2" />
                  <textarea value={taskDescription} onChange={(event) => setTaskDescription(event.target.value)} maxLength={2000} rows={2} placeholder="Add instructions or context (optional)…" aria-label="Project task description" className="min-w-0 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm sm:col-span-2" />
                  <select value={taskAssigneeId} onChange={(event) => setTaskAssigneeId(event.target.value)} aria-label="Assign project task" className="min-w-0 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm">
                    <option value="">Unassigned</option>
                    {team.map((member) => <option key={member.id} value={member.id}>{memberLabel(member)}</option>)}
                  </select>
                  <input type="date" value={taskDueDate} onChange={(event) => setTaskDueDate(event.target.value)} aria-label="Project task due date" className="min-w-0 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm" />
                  <select value={taskPriority} onChange={(event) => setTaskPriority(event.target.value as ProjectTask['priority'])} aria-label="Project task priority" className="min-w-0 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm">
                    <option value="low">Low priority</option><option value="medium">Medium priority</option><option value="high">High priority</option><option value="urgent">Urgent priority</option>
                  </select>
                  <button type="submit" disabled={creatingTask || !taskTitle.trim()} className="inline-flex items-center justify-center gap-1 rounded-xl bg-[var(--av-primary)] px-3 py-2 text-sm font-semibold text-[var(--av-primary-contrast)] disabled:opacity-50"><Plus size={15} /> Add task</button>
                </form>}
                <div className="mb-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-3">
                  <div className="flex items-center justify-between gap-2"><h4 className="text-xs font-semibold text-[var(--av-text)]">Task blockers</h4><span className="text-xs text-[var(--av-text-muted)]">{selectedTasks.filter((task) => taskDependencies.some((item) => item.dependent_id === task.id && !item.satisfied && selectedTasks.some((candidate) => candidate.id === item.prerequisite_id))).length} blocked</span></div>
                  <p className="mt-1 text-xs text-[var(--av-text-muted)]">Prerequisites are marked satisfied automatically when the prerequisite task is completed. You can also acknowledge an external prerequisite manually.</p>
                </div>
                <div className="space-y-2">
                  {selectedTasks.map((task) => (
                    <div key={task.id} className="flex items-start gap-3 rounded-xl border border-[var(--av-border)] p-3">
                      {task.status === 'done' ? <CheckCircle2 size={17} className="shrink-0 text-[var(--av-success)]" /> : <Circle size={17} className="shrink-0 text-[var(--av-text-muted)]" />}
                      <div className="min-w-0 flex-1">
                        {editingTaskId === task.id ? (
                          <div className="space-y-2">
                            <input value={taskTitle} onChange={(event) => setTaskTitle(event.target.value)} maxLength={180} aria-label="Edit task title" className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-sm" />
                            <textarea value={taskDescription} onChange={(event) => setTaskDescription(event.target.value)} maxLength={2000} rows={2} aria-label="Edit task description" className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-sm" />
                            <div className="grid grid-cols-2 gap-2">
                              <select value={taskAssigneeId} onChange={(event) => setTaskAssigneeId(event.target.value)} aria-label="Edit task assignee" className="min-w-0 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs"><option value="">Unassigned</option>{team.map((member) => <option key={member.id} value={member.id}>{memberLabel(member)}</option>)}</select>
                              <input type="date" value={taskDueDate} onChange={(event) => setTaskDueDate(event.target.value)} aria-label="Edit task due date" className="min-w-0 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs" />
                              <select value={taskPriority} onChange={(event) => setTaskPriority(event.target.value as ProjectTask['priority'])} aria-label="Edit task priority" className="min-w-0 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs"><option value="low">Low priority</option><option value="medium">Medium priority</option><option value="high">High priority</option><option value="urgent">Urgent priority</option></select>
                              <div className="flex justify-end gap-1"><button type="button" onClick={cancelEditingTask} className="rounded-lg border border-[var(--av-border)] px-2 py-1 text-xs">Cancel</button><button type="button" disabled={savingTaskDetails || !taskTitle.trim()} onClick={() => void saveTaskDetails(task)} className="rounded-lg bg-[var(--av-primary)] px-2 py-1 text-xs font-semibold text-[var(--av-primary-contrast)] disabled:opacity-50">{savingTaskDetails ? 'Saving…' : 'Save'}</button></div>
                            </div>
                          </div>
                        ) : (
                          <>
                            <p className={`truncate text-sm font-medium ${task.status === 'done' ? 'text-[var(--av-text-muted)] line-through' : 'text-[var(--av-text)]'}`}>{task.title}</p>
                            {task.description && <p className="mt-1 line-clamp-2 text-xs text-[var(--av-text-secondary)]">{task.description}</p>}
                            <p className="text-xs text-[var(--av-text-muted)]">{task.assignee_id ? memberLabel(memberById.get(task.assignee_id)) : 'Unassigned'} · {task.due_date ? formatDate(task.due_date) : 'No due date'} · {task.priority} priority · {Number(task.actual_hours ?? 0).toFixed(2)}h logged</p>
                            <div className="mt-3 space-y-2 rounded-lg bg-[var(--av-surface-2)] p-2">
                              <p className="text-xs font-semibold text-[var(--av-text)]">Discussion</p>
                              {taskComments.filter((comment) => comment.task_id === task.id).slice(0, 3).map((comment) => <div key={comment.id} className="text-xs"><p className="text-[var(--av-text)]">{comment.body}</p><p className="mt-0.5 text-[var(--av-text-muted)]">{memberLabel(memberById.get(comment.author_id ?? ''))} · {formatDate(comment.created_at.slice(0, 10))}</p></div>)}
                              <div className="flex gap-2"><input value={commentDrafts[task.id] ?? ''} onChange={(event) => setCommentDrafts((current) => ({ ...current, [task.id]: event.target.value }))} maxLength={2000} placeholder="Add a comment…" aria-label="Task comment" className="min-w-0 flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs" /><button type="button" disabled={savingCollaboration || !(commentDrafts[task.id] ?? '').trim()} onClick={() => void addTaskComment(task)} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs disabled:opacity-50">Send</button></div>
                            </div>
                            {task.status === 'done' && <div className="mt-2 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface-2)] p-2">
                              <div className="flex flex-wrap items-center justify-between gap-2">
                                <p className="text-xs font-semibold text-[var(--av-text)]">Task review</p>
                                <span className="rounded-full bg-[var(--av-surface)] px-2 py-1 text-xs text-[var(--av-text-secondary)]">{task.review_status === 'satisfactory' ? 'Approved' : task.review_status === 'needs_rework' ? 'Rework requested' : 'Awaiting review'}</span>
                              </div>
                              {task.review_comment && <p className="mt-2 text-xs text-[var(--av-text-secondary)]">{task.review_comment}</p>}
                              {task.reviewed_by && <p className="mt-1 text-xs text-[var(--av-text-muted)]">Reviewed by {memberLabel(memberById.get(task.reviewed_by))}{task.reviewed_at ? ` · ${formatDate(task.reviewed_at.slice(0, 10))}` : ''}</p>}
                              {canReviewTasks && <div className="mt-2 space-y-2">
                                <textarea value={reviewDrafts[task.id] ?? ''} onChange={(event) => setReviewDrafts((current) => ({ ...current, [task.id]: event.target.value }))} maxLength={2000} rows={2} placeholder="Review feedback or approval note (optional for approval)…" aria-label="Task review feedback" className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs" />
                                <div className="flex flex-wrap justify-end gap-2">
                                  <button type="button" disabled={savingReviewId === task.id || !(reviewDrafts[task.id] ?? '').trim()} onClick={() => void reviewTask(task, 'needs_rework')} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs disabled:opacity-50">Request rework</button>
                                  <button type="button" disabled={savingReviewId === task.id} onClick={() => void reviewTask(task, 'satisfactory')} className="rounded-lg bg-[var(--av-primary)] px-2 py-1.5 text-xs font-semibold text-[var(--av-primary-contrast)] disabled:opacity-50">{savingReviewId === task.id ? 'Saving…' : 'Approve task'}</button>
                                </div>
                              </div>}
                            </div>}
                            <div className="mt-2 rounded-lg bg-[var(--av-surface-2)] p-2">
                              <p className="mb-2 text-xs font-semibold text-[var(--av-text)]">Time tracking</p>
                              <div className="flex flex-wrap gap-2"><input type="number" min="0.01" max="9999.99" step="0.01" value={timeDrafts[task.id]?.hours ?? ''} onChange={(event) => setTimeDrafts((current) => ({ ...current, [task.id]: { hours: event.target.value, note: current[task.id]?.note ?? '' } }))} placeholder="Hours" aria-label="Hours to log" className="w-24 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs" /><input value={timeDrafts[task.id]?.note ?? ''} onChange={(event) => setTimeDrafts((current) => ({ ...current, [task.id]: { hours: current[task.id]?.hours ?? '', note: event.target.value } }))} maxLength={500} placeholder="What did you work on?" aria-label="Time log note" className="min-w-0 flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs" /><button type="button" disabled={savingCollaboration || !(timeDrafts[task.id]?.hours ?? '')} onClick={() => void addTaskTimeLog(task)} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs disabled:opacity-50">Log time</button></div>
                              {taskTimeLogs.filter((entry) => entry.task_id === task.id).slice(0, 3).map((entry) => <p key={entry.id} className="mt-1 text-xs text-[var(--av-text-muted)]">{Number(entry.hours).toFixed(2)}h · {entry.note || 'No note'} · {formatDate(entry.logged_at.slice(0, 10))}</p>)}
                            </div>
                            {taskDependencies.filter((item) => item.dependent_id === task.id && item.prerequisite_type === 'task').map((dependency) => {
                              const prerequisite = selectedTasks.find((item) => item.id === dependency.prerequisite_id)
                              if (!prerequisite) return null
                              return <div key={dependency.id} className="mt-2 flex flex-wrap items-center gap-2 rounded-lg bg-[var(--av-surface-2)] px-2 py-1.5 text-xs">
                                <span className={dependency.satisfied ? 'text-[var(--av-success)]' : 'text-[var(--av-warning)]'}>{dependency.satisfied ? 'Prerequisite met' : 'Blocked by'}: {prerequisite.title}</span>
                                {!dependency.satisfied && <button type="button" disabled={savingDependency} onClick={() => void markDependencySatisfied(dependency)} className="rounded-md border border-[var(--av-border)] px-2 py-1 font-medium hover:bg-[var(--av-surface)]">Mark satisfied</button>}
                              </div>
                            })}
                            {selectedTasks.length > 1 && <div className="mt-2 flex flex-wrap gap-2">
                              <select value={dependencySelections[task.id] ?? ''} onChange={(event) => setDependencySelections((current) => ({ ...current, [task.id]: event.target.value }))} aria-label="Choose task prerequisite" className="min-w-0 flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs">
                                <option value="">Add prerequisite…</option>
                                {selectedTasks.filter((candidate) => candidate.id !== task.id && !taskDependencies.some((item) => item.dependent_id === task.id && item.prerequisite_id === candidate.id)).map((candidate) => <option key={candidate.id} value={candidate.id}>{candidate.title}</option>)}
                              </select>
                              <button type="button" disabled={savingDependency || !dependencySelections[task.id]} onClick={() => void addTaskDependency(task)} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs font-medium disabled:opacity-50">Add dependency</button>
                            </div>}
                          </>
                        )}
                      </div>
                      {editingTaskId !== task.id && <button type="button" onClick={() => startEditingTask(task)} className="shrink-0 rounded-lg border border-[var(--av-border)] px-2 py-1 text-xs hover:bg-[var(--av-surface-2)]">Edit</button>}
                      <select aria-label={`Status for ${task.title}`} value={task.status} onChange={(event) => void updateTaskStatus(task, event.target.value as TaskStatus)} className="max-w-32 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs">
                        {TASK_STATUSES.map((status) => <option key={status.value} value={status.value}>{status.label}</option>)}
                      </select>
                    </div>
                  ))}
                  {selectedTasks.length === 0 && <p className="rounded-xl border border-dashed border-[var(--av-border)] p-5 text-center text-sm text-[var(--av-text-muted)]">No tasks linked yet. Add the first task above.</p>}
                </div>
              </section>
            </div>
            <footer className="flex items-center justify-between gap-3 border-t border-[var(--av-border)] p-4">
              <Link to="/app/tasks" className="text-sm font-medium text-[var(--av-primary)] hover:underline">Open all tasks</Link>
              <button type="button" onClick={() => setSelectedProjectId(null)} className="rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-[var(--av-primary-contrast)]">Done</button>
            </footer>
          </section>
        </AvenizeOverlay>
      )}
    </div>
  )
}
