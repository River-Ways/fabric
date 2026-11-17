import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { Plus, Trash2, Play, ArrowLeft, Copy, Pencil } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import AvenizeState from '../components/AvenizeState'

type TemplateTask = {
  title: string
  description?: string
  priority: 'low' | 'medium' | 'high' | 'urgent'
  due_offset_days?: number | null
  estimated_hours?: number | null
}

type ProjectTemplate = {
  id: string
  name: string
  description: string | null
  tasks: TemplateTask[]
  created_at: string
}

const emptyTask = (): TemplateTask => ({ title: '', priority: 'medium', due_offset_days: null, estimated_hours: null })

export default function ProjectTemplates() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const navigate = useNavigate()
  const businessId = staff?.business_id

  const [templates, setTemplates] = useState<ProjectTemplate[]>([])
  const [loading, setLoading] = useState(true)
  const [showEditor, setShowEditor] = useState(false)
  const [editing, setEditing] = useState<ProjectTemplate | null>(null)
  const [name, setName] = useState('')
  const [description, setDescription] = useState('')
  const [tasks, setTasks] = useState<TemplateTask[]>([emptyTask()])
  const [applyTemplate, setApplyTemplate] = useState<ProjectTemplate | null>(null)
  const [projectName, setProjectName] = useState('')
  const [projectDescription, setProjectDescription] = useState('')
  const [projectDueDate, setProjectDueDate] = useState('')

  const load = useCallback(async () => {
    if (!businessId) return
    setLoading(true)
    const { data, error } = await supabase
      .from('project_templates')
      .select('id,name,description,tasks,created_at')
      .eq('business_id', businessId)
      .order('created_at', { ascending: false })

    if (error) {
      console.error(error)
      showToast('Project templates could not be loaded', 'error')
    } else {
      setTemplates((data ?? []) as ProjectTemplate[])
    }
    setLoading(false)
  }, [businessId, showToast])

  useEffect(() => { void load() }, [load])

  const validTasks = useMemo(() => tasks.filter((task) => task.title.trim()), [tasks])

  const openCreate = () => {
    setEditing(null)
    setName('')
    setDescription('')
    setTasks([emptyTask()])
    setShowEditor(true)
  }

  const openEdit = (template: ProjectTemplate) => {
    setEditing(template)
    setName(template.name)
    setDescription(template.description ?? '')
    setTasks(template.tasks.length ? template.tasks : [emptyTask()])
    setShowEditor(true)
  }

  const saveTemplate = async () => {
    if (!businessId || !name.trim() || validTasks.length === 0) {
      showToast('Add a template name and at least one task', 'error')
      return
    }

    const payload = {
      business_id: businessId,
      name: name.trim(),
      description: description.trim() || null,
      tasks: validTasks,
      created_by: staff?.user_id ?? null,
    }

    const result = editing
      ? await supabase.from('project_templates').update(payload).eq('id', editing.id).eq('business_id', businessId)
      : await supabase.from('project_templates').insert(payload)

    if (result.error) {
      console.error(result.error)
      showToast('Template could not be saved', 'error')
      return
    }

    showToast(editing ? 'Template updated' : 'Template created', 'success')
    setShowEditor(false)
    await load()
  }

  const deleteTemplate = async (template: ProjectTemplate) => {
    if (!confirm(`Delete “${template.name}”? Existing projects created from it will not be changed.`)) return
    const { error } = await supabase
      .from('project_templates')
      .delete()
      .eq('id', template.id)
      .eq('business_id', businessId)
    if (error) {
      showToast('Template could not be deleted', 'error')
      return
    }
    showToast('Template deleted', 'success')
    await load()
  }

  const createFromTemplate = async () => {
    if (!businessId || !applyTemplate || !projectName.trim()) {
      showToast('Enter a project name', 'error')
      return
    }

    const { data, error } = await supabase.rpc('create_project_from_template', {
      p_business_id: businessId,
      p_template_id: applyTemplate.id,
      p_project_name: projectName.trim(),
      p_description: projectDescription.trim() || null,
      p_owner_id: staff?.id ?? null,
      p_due_date: projectDueDate || null,
    })

    if (error) {
      console.error(error)
      showToast('Project could not be created from this template', 'error')
      return
    }

    showToast(`Project created with ${applyTemplate.tasks.length} starter tasks`, 'success')
    setApplyTemplate(null)
    setProjectName('')
    setProjectDescription('')
    setProjectDueDate('')
    if (data) navigate('/app/projects')
  }

  return (
    <div className="pb-20">
      <div className="flex items-center justify-between gap-3 mb-6">
        <div className="flex items-center gap-3">
          <Link to="/app/projects" className="p-2 rounded-lg hover:bg-[var(--av-surface-2)]" aria-label="Back to projects">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h1 className="text-xl font-medium">Project Templates</h1>
            <p className="text-sm text-[var(--av-text-secondary)]">Start repeatable work with the right tasks already mapped.</p>
          </div>
        </div>
        <button onClick={openCreate} className="flex items-center gap-2 px-4 py-2 rounded-lg avenize-gradient text-white text-sm font-medium">
          <Plus size={16} /> New template
        </button>
      </div>

      {loading ? (
        <AvenizeState kind="loading" title="Loading templates" description="Preparing your reusable project patterns." />
      ) : templates.length === 0 ? (
        <AvenizeState kind="first-use" title="No project templates yet" description="Save a repeatable delivery pattern once, then use it to create projects with their starter tasks." />
      ) : (
        <div className="grid gap-4 md:grid-cols-2">
          {templates.map((template) => (
            <article key={template.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-5">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <h2 className="font-semibold">{template.name}</h2>
                  {template.description && <p className="text-sm text-[var(--av-text-secondary)] mt-1">{template.description}</p>}
                </div>
                <span className="text-xs px-2 py-1 rounded-full bg-[var(--av-surface-2)]">{template.tasks.length} tasks</span>
              </div>
              <div className="mt-4 space-y-2">
                {template.tasks.slice(0, 5).map((task, index) => (
                  <div key={`${template.id}-${index}`} className="text-sm flex items-center gap-2">
                    <span className="w-5 h-5 rounded-full bg-[var(--av-surface-2)] flex items-center justify-center text-[10px]">{index + 1}</span>
                    <span className="truncate">{task.title}</span>
                  </div>
                ))}
                {template.tasks.length > 5 && <p className="text-xs text-[var(--av-text-muted)]">+{template.tasks.length - 5} more</p>}
              </div>
              <div className="flex items-center gap-2 mt-5 pt-4 border-t border-[var(--av-border)]">
                <button onClick={() => setApplyTemplate(template)} className="flex-1 flex items-center justify-center gap-2 px-3 py-2 rounded-lg avenize-gradient text-white text-sm font-medium">
                  <Play size={15} /> Use template
                </button>
                <button onClick={() => openEdit(template)} className="p-2 rounded-lg hover:bg-[var(--av-surface-2)]" title="Edit template"><Pencil size={16} /></button>
                <button onClick={() => deleteTemplate(template)} className="p-2 rounded-lg hover:bg-[var(--av-danger-soft)] text-[var(--av-danger)]" title="Delete template"><Trash2 size={16} /></button>
              </div>
            </article>
          ))}
        </div>
      )}

      {showEditor && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-2xl max-h-[90vh] overflow-y-auto">
            <div className="p-5 border-b border-[var(--av-border)]">
              <h2 className="font-semibold">{editing ? 'Edit project template' : 'New project template'}</h2>
            </div>
            <div className="p-5 space-y-4">
              <input value={name} onChange={(e) => setName(e.target.value)} placeholder="Template name" className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm" />
              <textarea value={description} onChange={(e) => setDescription(e.target.value)} placeholder="What kind of project is this for?" className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm min-h-20" />
              <div>
                <div className="flex items-center justify-between mb-2">
                  <h3 className="font-medium text-sm">Starter tasks</h3>
                  <button onClick={() => setTasks((prev) => [...prev, emptyTask()])} className="text-sm flex items-center gap-1"><Plus size={14} /> Add task</button>
                </div>
                <div className="space-y-3">
                  {tasks.map((task, index) => (
                    <div key={index} className="rounded-xl border border-[var(--av-border)] p-3">
                      <div className="flex gap-2">
                        <input value={task.title} onChange={(e) => setTasks((prev) => prev.map((item, i) => i === index ? { ...item, title: e.target.value } : item))} placeholder={`Task ${index + 1}`} className="flex-1 px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm" />
                        <button onClick={() => setTasks((prev) => prev.length > 1 ? prev.filter((_, i) => i !== index) : prev)} className="p-2 rounded-lg hover:bg-[var(--av-danger-soft)] text-[var(--av-danger)]" aria-label={`Remove task ${index + 1}`}><Trash2 size={15} /></button>
                      </div>
                      <div className="grid grid-cols-3 gap-2 mt-2">
                        <select value={task.priority} onChange={(e) => setTasks((prev) => prev.map((item, i) => i === index ? { ...item, priority: e.target.value as TemplateTask['priority'] } : item))} className="px-3 py-2 rounded-lg border border-[var(--av-border)] text-xs">
                          <option value="low">Low</option><option value="medium">Medium</option><option value="high">High</option><option value="urgent">Urgent</option>
                        </select>
                        <input type="number" min="0" value={task.due_offset_days ?? ''} onChange={(e) => setTasks((prev) => prev.map((item, i) => i === index ? { ...item, due_offset_days: e.target.value === '' ? null : Number(e.target.value) } : item))} placeholder="Days after due date" className="px-3 py-2 rounded-lg border border-[var(--av-border)] text-xs" />
                        <input type="number" min="0" step="0.25" value={task.estimated_hours ?? ''} onChange={(e) => setTasks((prev) => prev.map((item, i) => i === index ? { ...item, estimated_hours: e.target.value === '' ? null : Number(e.target.value) } : item))} placeholder="Estimated hours" className="px-3 py-2 rounded-lg border border-[var(--av-border)] text-xs" />
                      </div>
                    </div>
                  ))}
                </div>
              </div>
              <div className="flex gap-3 pt-2">
                <button onClick={() => setShowEditor(false)} className="flex-1 px-4 py-2.5 rounded-xl border border-[var(--av-border)]">Cancel</button>
                <button onClick={saveTemplate} className="flex-1 px-4 py-2.5 rounded-xl avenize-gradient text-white font-medium">{editing ? 'Save changes' : 'Create template'}</button>
              </div>
            </div>
          </div>
        </div>
      )}

      {applyTemplate && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg p-5">
            <h2 className="font-semibold">Create from {applyTemplate.name}</h2>
            <p className="text-sm text-[var(--av-text-secondary)] mt-1">Avenize will create the project and its {applyTemplate.tasks.length} starter tasks together.</p>
            <div className="space-y-3 mt-5">
              <input value={projectName} onChange={(e) => setProjectName(e.target.value)} placeholder="Project name" className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm" />
              <textarea value={projectDescription} onChange={(e) => setProjectDescription(e.target.value)} placeholder="Project description" className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm" />
              <input type="date" value={projectDueDate} onChange={(e) => setProjectDueDate(e.target.value)} className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm" />
            </div>
            <div className="flex gap-3 mt-5">
              <button onClick={() => setApplyTemplate(null)} className="flex-1 px-4 py-2.5 rounded-xl border border-[var(--av-border)]">Cancel</button>
              <button onClick={createFromTemplate} className="flex-1 px-4 py-2.5 rounded-xl avenize-gradient text-white font-medium"><Copy size={15} className="inline mr-1" /> Create project</button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
