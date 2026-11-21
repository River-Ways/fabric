import { useState, useEffect } from 'react'
import {
  Zap, Plus, Play, Pause, Trash2, Edit2, Clock, AlertTriangle,
  GitBranch, Database, Mail, Bell, User, FileText,
  RefreshCw
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useActiveBusinessId } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'

interface Workflow {
  id: string
  name: string
  description?: string
  trigger_type: string
  trigger_config?: Record<string, any>
  steps: WorkflowStep[]
  is_active: boolean
  run_count: number
  last_run_at?: string
  last_error?: string
  scope?: 'personal' | 'team' | 'company'
  category?: string
  created_by?: string | null
  owner_id?: string | null
  schedule_interval_minutes?: number | null
  next_run_at?: string | null
  last_scheduled_at?: string | null
  created_at: string
}

interface WorkflowStep {
  id: string
  type: 'action' | 'condition' | 'delay' | 'notification'
  config: Record<string, any>
  next?: string[]
}

const TRIGGER_TYPES = [
  { value: 'manual', label: 'Manual', desc: 'Start this process when you need it' },
  { value: 'on_create', label: 'When it starts', desc: 'Run automatically when the selected business event happens' },
  { value: 'on_update', label: 'When it changes', desc: 'Run automatically when the selected business event happens' },
  { value: 'scheduled', label: 'On a schedule', desc: 'Run automatically at a repeat interval' },
]

const EVENT_OPTIONS = [
  { value: 'lead_created', label: 'A new lead is created', entity: 'leads' },
  { value: 'deal_created', label: 'A new deal is created', entity: 'deals' },
  { value: 'invoice_created', label: 'A new invoice is created', entity: 'invoices' },
  { value: 'invoice_sent', label: 'An invoice is sent', entity: 'invoices' },
  { value: 'payment_failed', label: 'A payment fails', entity: 'payments' },
  { value: 'expense_created', label: 'An expense is submitted', entity: 'expense_claims' },
  { value: 'expense_approved', label: 'An expense is approved', entity: 'expense_claims' },
  { value: 'expense_rejected', label: 'An expense is rejected', entity: 'expense_claims' },
  { value: 'project_created', label: 'A project is created', entity: 'projects' },
  { value: 'project_completed', label: 'A project is completed', entity: 'projects' },
  { value: 'task_created', label: 'A task is created', entity: 'tasks' },
  { value: 'task_overdue', label: 'A task becomes overdue', entity: 'tasks' },
  { value: 'purchase_created', label: 'A purchase order is created', entity: 'purchase_orders' },
  { value: 'purchase_approved', label: 'A purchase order is approved', entity: 'purchase_orders' },
  { value: 'supplier_created', label: 'A supplier is created', entity: 'avenize_suppliers' },
  { value: 'subscription_started', label: 'A subscription starts', entity: 'business_subscriptions' },
  { value: 'subscription_cancelled', label: 'A subscription is cancelled', entity: 'business_subscriptions' },
  { value: 'EmployeeJoined', label: 'New employee is added', entity: 'staff' },
  { value: 'EmployeeExited', label: 'Employee exits', entity: 'staff' },
  { value: 'DealWon', label: 'A deal is won', entity: 'deals' },
  { value: 'DealLost', label: 'A deal is lost', entity: 'deals' },
  { value: 'PaymentReceived', label: 'A payment is received', entity: 'payments' },
  { value: 'InvoiceOverdue', label: 'An invoice becomes overdue', entity: 'invoices' },
  { value: 'TaskCompleted', label: 'A task is completed', entity: 'tasks' },
  { value: 'TaskOverdue', label: 'A task becomes overdue', entity: 'tasks' },
  { value: 'ProjectDelayed', label: 'A project is delayed', entity: 'projects' },
  { value: 'ContractExpiring', label: 'A contract is nearing expiry', entity: 'contracts' },
  { value: 'CustomerInactive', label: 'A customer becomes inactive', entity: 'customers' },
  { value: 'CampaignConverted', label: 'A campaign converts', entity: 'campaigns' },
  { value: 'InventoryLow', label: 'Inventory becomes low', entity: 'inventory' },
  { value: 'PayrollDue', label: 'Payroll becomes due', entity: 'payroll' },
]

const SCHEDULE_OPTIONS = [
  { value: 15, label: 'Every 15 minutes' },
  { value: 30, label: 'Every 30 minutes' },
  { value: 60, label: 'Every hour' },
  { value: 240, label: 'Every 4 hours' },
  { value: 1440, label: 'Every day' },
]

const ACTION_TYPES = [
  { value: 'send_notification', label: 'Send Notification', icon: Bell, color: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' },
  { value: 'create_task', label: 'Create Task', icon: FileText, color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
  { value: 'send_message', label: 'Send Message', icon: Bell, color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
  { value: 'share_document', label: 'Share Document', icon: FileText, color: 'bg-[var(--av-success-soft)] text-[var(--av-success)]' },
]

const PROCESS_TEMPLATES = [
  { name: 'New Employee Onboarding', category: 'onboarding', description: 'Notify, share documents and create onboarding work.', steps: [
    { id: 'template_notify', type: 'action', config: { action_type: 'send_notification', message: 'New employee onboarding has started.' } },
    { id: 'template_docs', type: 'action', config: { action_type: 'share_document', message: 'Welcome to the team. Please review the attached onboarding documents.' } },
    { id: 'template_task', type: 'action', config: { action_type: 'create_task', title: 'Complete employee onboarding checklist', priority: 'medium', due_hours: '24' } },
  ] },
  { name: 'New Customer Onboarding', category: 'onboarding', description: 'Create the first customer tasks and send the welcome pack.', steps: [
    { id: 'template_customer_task', type: 'action', config: { action_type: 'create_task', title: 'Prepare customer account', priority: 'high', due_hours: '24' } },
    { id: 'template_customer_docs', type: 'action', config: { action_type: 'share_document', message: 'Welcome. Here is your customer welcome pack.' } },
  ] },
]

const ENTITY_TYPES = [
  { value: 'contacts', label: 'Contacts' },
  { value: 'tasks', label: 'Tasks' },
  { value: 'invoices', label: 'Invoices' },
  { value: 'staff', label: 'Staff' },
  { value: 'leads', label: 'Leads' },
  { value: 'projects', label: 'Projects' },
]

export default function WorkflowBuilderPage() {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const [activeStaffId, setActiveStaffId] = useState<string | null>(null)
  
  const [workflows, setWorkflows] = useState<Workflow[]>([])
  const [loading, setLoading] = useState(true)
  const [showModal, setShowModal] = useState(false)
  const [editingWorkflow, setEditingWorkflow] = useState<Workflow | null>(null)
  const [runningWorkflowId, setRunningWorkflowId] = useState<string | null>(null)
  const [runMessage, setRunMessage] = useState<string | null>(null)
  const [members, setMembers] = useState<any[]>([])
  const [documents, setDocuments] = useState<any[]>([])
  const [channels, setChannels] = useState<any[]>([])

  // Form state
  const [form, setForm] = useState({
    name: '',
    description: '',
    triggerType: 'manual',
    entityType: 'tasks',
    eventType: 'EmployeeJoined',
    scheduleIntervalMinutes: 60,
    steps: [] as WorkflowStep[],
  })

  useEffect(() => {
    setWorkflows([])
    setMembers([])
    setDocuments([])
    setChannels([])
    setActiveStaffId(null)
    if (!businessId || !staff?.user_id) { setLoading(false); return }
    setLoading(true)
    void loadWorkflows()
  }, [businessId, staff?.user_id])

  async function loadWorkflows() {
    if (!businessId || !staff?.user_id) { setLoading(false); return }
    setLoading(true)

    try {
      const { data: membership } = await supabase.from('staff').select('id')
        .eq('user_id', staff.user_id).eq('business_id', businessId).eq('is_active', true).maybeSingle()
      if (!membership) { setWorkflows([]); setLoading(false); return }
      setActiveStaffId(membership.id)
      const [{ data }, { data: memberData }, { data: docData }, { data: channelData }] = await Promise.all([
        supabase
          .from('workflows')
          .select('*')
          .eq('business_id', businessId)
          .order('created_at', { ascending: false }),
        supabase.from('staff').select('id,name,full_name').eq('business_id', businessId).eq('is_active', true).order('name'),
        supabase.from('company_documents').select('id,title,file_url').eq('business_id', businessId).eq('status', 'active').order('title'),
        supabase.rpc('get_my_channels', { p_business_id: businessId }),
      ])
      setMembers(memberData || [])
      setDocuments(docData || [])
      setChannels(channelData || [])
      setWorkflows(data || [])
    } catch (e) {
      console.error('Failed to load workflows:', e)
    } finally {
      setLoading(false)
    }
  }

  async function handleSaveWorkflow() {
    if (!businessId || !activeStaffId || !form.name) return

    try {
      const workflowData = {
        business_id: businessId,
        name: form.name,
        description: form.description,
        trigger_type: form.triggerType,
        trigger_config: {
          entity_type: form.entityType,
          ...(form.triggerType === 'on_create' || form.triggerType === 'on_update'
            ? { event_type: form.eventType }
            : {}),
        },
        schedule_interval_minutes: form.triggerType === 'scheduled' ? form.scheduleIntervalMinutes : null,
        next_run_at: form.triggerType === 'scheduled' ? new Date().toISOString() : null,
        steps: form.steps,
        is_active: false,
        created_by: activeStaffId,
        owner_id: activeStaffId,
        scope: 'personal',
        category: 'custom',
      }

      if (editingWorkflow) {
        const { error } = await supabase
          .from('workflows')
          .update(workflowData)
          .eq('id', editingWorkflow.id).eq('business_id', businessId)
        if (error) throw error
      } else {
        const { error } = await supabase.from('workflows').insert(workflowData)
        if (error) throw error
      }

      setShowModal(false)
      setEditingWorkflow(null)
      setForm({ name: '', description: '', triggerType: 'manual', entityType: 'tasks', eventType: 'EmployeeJoined', scheduleIntervalMinutes: 60, steps: [] })
      await loadWorkflows()
    } catch (e) {
      console.error('Failed to save workflow:', e)
      alert('That workflow could not be saved — please try again.')
    }
  }

  async function handleRunWorkflow(workflow: Workflow) {
    if (!businessId || !activeStaffId || runningWorkflowId) return
    setRunningWorkflowId(workflow.id)
    setRunMessage(null)
    try {
      const { data: runId, error } = await supabase.rpc('execute_business_workflow', {
        p_workflow_id: workflow.id,
        p_actor_staff_id: activeStaffId,
        p_input: { idempotency_key: `manual-${workflow.id}-${Date.now()}` },
      })
      if (error) throw error
      const { data: run, error: runError } = await supabase
        .from('workflow_runs')
        .select('status,error_message')
        .eq('id', runId)
        .maybeSingle()
      if (runError) throw runError
      if (run?.status === 'failed') {
        setRunMessage(`Process run failed: ${run.error_message || 'The process needs attention.'}`)
      } else {
        setRunMessage(`Process ${run?.status || 'started'} successfully. Run: ${runId}`)
      }
      await loadWorkflows()
    } catch (error) {
      const message = error instanceof Error ? error.message : 'This process could not be started.'
      console.error('Workflow execution failed:', error)
      setRunMessage(message)
      await loadWorkflows()
    } finally {
      setRunningWorkflowId(null)
    }
  }

  async function handleToggleWorkflow(workflow: Workflow) {
    try {
      const activating = !workflow.is_active
      const { error } = await supabase
        .from('workflows')
        .update({
          is_active: activating,
          next_run_at: activating && workflow.trigger_type === 'scheduled' ? new Date().toISOString() : null,
        })
        .eq('id', workflow.id)
      if (error) throw error
      await loadWorkflows()
    } catch (e) {
      console.error('Failed to toggle workflow:', e)
      alert('That workflow could not be updated — please try again.')
    }
  }

  async function handleDeleteWorkflow(id: string) {
    if (!confirm('Delete this workflow?')) return

    const { error } = await supabase.from('workflows').delete().eq('id', id)
    if (error) {
      console.error('Failed to delete workflow:', error)
      alert('That workflow could not be deleted — please try again.')
      return
    }
    loadWorkflows()
  }

  function editWorkflow(workflow: Workflow) {
    setEditingWorkflow(workflow)
    setForm({
      name: workflow.name,
      description: workflow.description || '',
      triggerType: workflow.trigger_type,
      entityType: workflow.trigger_config?.entity_type || 'tasks',
      eventType: workflow.trigger_config?.event_type || 'EmployeeJoined',
      scheduleIntervalMinutes: workflow.schedule_interval_minutes || 60,
      steps: workflow.steps || [],
    })
    setShowModal(true)
  }

  function addStep(type: WorkflowStep['type']) {
    const newStep: WorkflowStep = {
      id: `step_${Date.now()}`,
      type,
      config: type === 'action' ? { action_type: 'send_notification' } : {},
    }
    setForm({ ...form, steps: [...form.steps, newStep] })
  }

  function removeStep(stepId: string) {
    setForm({ ...form, steps: form.steps.filter(s => s.id !== stepId) })
  }

  function updateStep(stepId: string, config: Record<string, any>) {
    setForm({
      ...form,
      steps: form.steps.map(s => s.id === stepId ? { ...s, config: { ...s.config, ...config } } : s)
    })
  }

  

  return (
    <div className="max-w-6xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-primary)] flex items-center justify-center">
            <GitBranch size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-black">Workflows</h1>
            <p className="text-sm text-black">Set up repeated work once and run it again whenever the business needs it.</p>
          </div>
        </div>
        <button
          onClick={() => setShowModal(true)}
          className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm"
        >
          <Plus size={16} />
          New Workflow
        </button>
      </div>

      {runMessage && <div className="mb-4 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm">{runMessage}</div>}

      <div className="mb-6"><div className="flex items-center justify-between mb-3"><div><h2 className="font-medium">Start from a template</h2><p className="text-xs text-black">You can change every step before saving.</p></div></div><div className="grid md:grid-cols-2 gap-3">{PROCESS_TEMPLATES.map(template => <button key={template.name} onClick={() => { setEditingWorkflow(null); setForm({ name: template.name, description: template.description, triggerType: 'manual', entityType: template.category, eventType: 'EmployeeJoined', scheduleIntervalMinutes: 60, steps: template.steps as WorkflowStep[] }); setShowModal(true) }} className="text-left bg-white rounded-2xl border border-black/[0.06] p-4 hover:border-[var(--av-primary)]/40"><div className="flex items-center gap-3"><div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)] flex items-center justify-center text-[var(--av-primary)]"><GitBranch size={18}/></div><div><div className="font-medium text-sm">{template.name}</div><div className="text-xs text-black capitalize">{template.category}</div></div></div><p className="text-xs text-black mt-3">{template.description}</p></button>)}</div></div>

      {/* Workflows List */}
      {loading ? (
        <div className="text-center py-20 text-black">
          <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
          Loading workflows...
        </div>
      ) : workflows.length === 0 ? (
        <div className="bg-white rounded-2xl border border-black/[0.06] p-12 text-center">
          <GitBranch size={48} className="mx-auto text-black/50 mb-4" />
          <h3 className="text-lg font-medium mb-2">No workflows yet</h3>
          <p className="text-black mb-4">Create your first workflow to automate tasks</p>
          <button
            onClick={() => setShowModal(true)}
            className="px-6 py-3 rounded-xl bg-[var(--av-primary, #4285F4)] text-white font-medium"
          >
            Create Workflow
          </button>
        </div>
      ) : (
        <div className="space-y-4">
          {workflows.map(workflow => (
            <div key={workflow.id} className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
              <div className="p-4 flex items-center gap-4">
                <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${
                  workflow.is_active 
                    ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' 
                    : 'bg-black/10 text-black'
                }`}>
                  <Zap size={24} />
                </div>
                <div className="flex-1">
                  <div className="flex items-center gap-2">
                    <span className="font-medium">{workflow.name}</span>
                    <span className={`px-2 py-0.5 rounded text-xs ${
                      workflow.is_active 
                        ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' 
                        : 'bg-black/10 text-black'
                    }`}>
                      {workflow.is_active ? 'Active' : 'Inactive'}
                    </span>
                  </div>
                  <div className="flex items-center gap-4 mt-1 text-sm text-black">
                    <span className="capitalize">{workflow.trigger_type.replace('_', ' ')}</span>
                    <span>•</span>
                    <span>{workflow.steps?.length || 0} steps</span>
                    <span>•</span>
                    <span>{workflow.run_count} runs</span>
                  </div>
                </div>
                <div className="flex items-center gap-2">
                  <button
                    onClick={() => void handleRunWorkflow(workflow)}
                    disabled={!workflow.is_active || runningWorkflowId === workflow.id}
                    className="p-2 rounded-lg bg-[var(--av-primary-soft)] text-[var(--av-primary)] disabled:opacity-40"
                    title="Run now"
                  >
                    <Play size={18} />
                  </button>
                  <button
                    onClick={() => handleToggleWorkflow(workflow)}
                    className={`p-2 rounded-lg ${
                      workflow.is_active 
                        ? 'bg-[var(--av-warning-soft)] text-[var(--av-warning)] hover:bg-amber-100' 
                        : 'bg-[var(--av-success-soft)] text-[var(--av-success)] hover:bg-green-100'
                    }`}
                    title={workflow.is_active ? 'Pause' : 'Activate'}
                  >
                    {workflow.is_active ? <Pause size={18} /> : <Play size={18} />}
                  </button>
                  <button
                    onClick={() => editWorkflow(workflow)}
                    className="p-2 rounded-lg hover:bg-black/10"
                  >
                    <Edit2 size={18} />
                  </button>
                  <button
                    onClick={() => handleDeleteWorkflow(workflow.id)}
                    className="p-2 rounded-lg hover:bg-[var(--av-danger-soft)] text-[var(--av-danger)]"
                  >
                    <Trash2 size={18} />
                  </button>
                </div>
              </div>
              
              {/* Last Error */}
              {workflow.last_error && (
                <div className="px-4 pb-4">
                  <div className="p-3 bg-[var(--av-danger-soft)] rounded-lg flex items-center gap-2 text-[var(--av-danger)] text-sm">
                    <AlertTriangle size={16} />
                    {workflow.last_error}
                  </div>
                </div>
              )}
            </div>
          ))}
        </div>
      )}

      {/* Create/Edit Modal */}
      {showModal && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4 overflow-y-auto">
          <div className="bg-white rounded-2xl shadow-2xl w-full max-w-2xl my-8">
            <div className="p-6 border-b border-black/[0.06]">
              <h2 className="text-lg font-bold">{editingWorkflow ? 'Edit Workflow' : 'Create Workflow'}</h2>
            </div>

            <div className="p-6 space-y-6 max-h-[70vh] overflow-y-auto">
              {/* Basic Info */}
              <div>
                <label className="block text-sm font-medium mb-2">Workflow Name</label>
                <input
                  type="text"
                  value={form.name}
                  onChange={(e) => setForm({ ...form, name: e.target.value })}
                  className="w-full px-4 py-3 rounded-xl border border-black/10"
                  placeholder="e.g., Welcome Email Sequence"
                />
              </div>

              <div>
                <label className="block text-sm font-medium mb-2">Description</label>
                <textarea
                  value={form.description}
                  onChange={(e) => setForm({ ...form, description: e.target.value })}
                  className="w-full px-4 py-3 rounded-xl border border-black/10 resize-none"
                  rows={2}
                  placeholder="What does this workflow do?"
                />
              </div>

              {/* Trigger */}
              <div>
                <label className="block text-sm font-medium mb-2">Trigger</label>
                <p className="text-xs text-black mb-2">When should this workflow run?</p>
                <div className="grid grid-cols-2 gap-3">
                  {TRIGGER_TYPES.map(trigger => (
                    <button
                      key={trigger.value}
                      onClick={() => setForm({ ...form, triggerType: trigger.value })}
                      className={`p-3 rounded-xl border-2 text-left transition ${
                        form.triggerType === trigger.value
                          ? 'border-[var(--av-primary, #4285F4)] bg-[var(--av-primary, #4285F4)]/5'
                          : 'border-black/10 hover:border-black/20'
                      }`}
                    >
                      <div className="font-medium text-sm">{trigger.label}</div>
                      <div className="text-xs text-black">{trigger.desc}</div>
                    </button>
                  ))}
                </div>
              </div>

              {/* Entity Type (for non-manual triggers) */}
              {form.triggerType !== 'manual' && (
                <div>
                  <label className="block text-sm font-medium mb-2">Entity Type</label>
                  <select
                    value={form.entityType}
                    onChange={(e) => setForm({ ...form, entityType: e.target.value })}
                    className="w-full px-4 py-3 rounded-xl border border-black/10"
                  >
                    {ENTITY_TYPES.map(entity => (
                      <option key={entity.value} value={entity.value}>{entity.label}</option>
                    ))}
                  </select>
                </div>
              )}

              {/* Steps */}
              <div>
                <label className="block text-sm font-medium mb-2">Steps</label>
                <p className="text-xs text-black mb-3">Add actions to perform when triggered</p>

                {/* Existing Steps */}
                <div className="space-y-3 mb-4">
                  {form.steps.map((step, index) => {
                    
                    return (
                      <div key={step.id} className="p-4 bg-black/[0.02] rounded-xl flex items-start gap-3">
                        <div className="w-8 h-8 rounded-lg bg-[var(--av-primary, #4285F4)]/10 flex items-center justify-center text-[var(--av-primary, #4285F4)]">
                          <span className="text-sm font-bold">{index + 1}</span>
                        </div>
                        <div className="flex-1">
                          <div className="font-medium text-sm capitalize">{step.type}</div>
                          {step.type === 'action' && (
                            <select
                              value={step.config.action_type}
                              onChange={(e) => updateStep(step.id, { action_type: e.target.value })}
                              className="w-full mt-2 px-3 py-2 rounded-lg border border-black/10 text-sm"
                            >
                              {ACTION_TYPES.map(action => (
                                <option key={action.value} value={action.value}>{action.label}</option>
                              ))}
                            </select>
                          )}
                          {step.type === 'action' && step.config.action_type === 'send_notification' && <div className="grid md:grid-cols-2 gap-2 mt-2"><select value={step.config.staff_id || ''} onChange={e => updateStep(step.id,{staff_id:e.target.value})} className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm"><option value="">Choose recipient</option>{members.map(m => <option key={m.id} value={m.id}>{m.full_name || m.name}</option>)}</select><input value={step.config.message || ''} onChange={e => updateStep(step.id,{message:e.target.value})} placeholder="Notification message" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm"/></div>}
                          {step.type === 'action' && step.config.action_type === 'create_task' && <div className="grid md:grid-cols-3 gap-2 mt-2"><input value={step.config.title || ''} onChange={e => updateStep(step.id,{title:e.target.value})} placeholder="Task title" className="md:col-span-2 w-full px-3 py-2 rounded-lg border border-black/10 text-sm"/><select value={step.config.assignee_id || ''} onChange={e => updateStep(step.id,{assignee_id:e.target.value})} className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm"><option value="">Unassigned</option>{members.map(m => <option key={m.id} value={m.id}>{m.full_name || m.name}</option>)}</select><input type="number" value={step.config.due_hours || '24'} onChange={e => updateStep(step.id,{due_hours:e.target.value})} placeholder="Due in hours" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm"/></div>}
                          {step.type === 'action' && (step.config.action_type === 'send_message' || step.config.action_type === 'share_document') && <div className="grid md:grid-cols-2 gap-2 mt-2"><select value={step.config.channel_id || ''} onChange={e => updateStep(step.id,{channel_id:e.target.value})} className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm"><option value="">Choose conversation</option>{channels.map(ch => <option key={ch.id} value={ch.id}>{ch.type === 'direct' ? (ch.description || 'Direct message') : '#' + ch.name}</option>)}</select>{step.config.action_type === 'share_document' && <select value={step.config.document_id || ''} onChange={e => updateStep(step.id,{document_id:e.target.value})} className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm"><option value="">Choose document</option>{documents.map(d => <option key={d.id} value={d.id}>{d.title}</option>)}</select>}<input value={step.config.message || ''} onChange={e => updateStep(step.id,{message:e.target.value})} placeholder="Message" className="md:col-span-2 w-full px-3 py-2 rounded-lg border border-black/10 text-sm"/></div>}
                          {step.type === 'action' && step.config.action_type === 'share_document' && <select value={step.config.access || 'view'} onChange={e => updateStep(step.id,{access:e.target.value})} className="mt-2 w-full px-3 py-2 rounded-lg border border-black/10 text-sm"><option value="view">View</option><option value="download">Download</option><option value="edit">Edit</option><option value="sign">Sign</option><option value="approve">Approve</option></select>}
                        </div>
                        <button
                          onClick={() => removeStep(step.id)}
                          className="p-1.5 rounded hover:bg-[var(--av-danger-soft)] text-[var(--av-danger)]"
                        >
                          <Trash2 size={16} />
                        </button>
                      </div>
                    )
                  })}
                </div>

                {/* Add Step Buttons */}
                <div className="flex flex-wrap gap-2">
                  <button
                    onClick={() => addStep('action')}
                    className="flex items-center gap-2 px-3 py-2 rounded-lg bg-black/10 text-sm hover:bg-black/10"
                  >
                    <Plus size={14} />
                    Add Action
                  </button>
                  <button
                    onClick={() => addStep('condition')}
                    className="flex items-center gap-2 px-3 py-2 rounded-lg bg-black/10 text-sm hover:bg-black/10"
                  >
                    <GitBranch size={14} />
                    Add Condition
                  </button>
                  <button
                    onClick={() => addStep('delay')}
                    className="flex items-center gap-2 px-3 py-2 rounded-lg bg-black/10 text-sm hover:bg-black/10"
                  >
                    <Clock size={14} />
                    Add Delay
                  </button>
                </div>
              </div>
            </div>

            <div className="p-6 border-t border-black/[0.06] flex gap-3">
              <button
                onClick={() => {
                  setShowModal(false)
                  setEditingWorkflow(null)
                  setForm({ name: '', description: '', triggerType: 'manual', entityType: 'tasks', eventType: 'EmployeeJoined', scheduleIntervalMinutes: 60, steps: [] })
                }}
                className="flex-1 px-4 py-3 rounded-xl border border-black/10 font-medium"
              >
                Cancel
              </button>
              <button
                onClick={handleSaveWorkflow}
                disabled={!form.name}
                className="flex-1 px-4 py-3 rounded-xl bg-[var(--av-primary, #4285F4)] text-white font-medium disabled:opacity-50"
              >
                {editingWorkflow ? 'Update' : 'Create'} Workflow
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
