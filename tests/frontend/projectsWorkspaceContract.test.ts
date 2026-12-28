import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(__dirname, '../../', path), 'utf8')

describe('Avenize Projects workspace contract', () => {
  const page = read('src/pages/ProjectsWorkspace.tsx')
  const routes = read('src/App.tsx')
  const reviewMigration = read('supabase/migrations/20261228000100_project_task_review_rpc.sql')

  it('uses the canonical projects and tasks entities, not a second jobs-backed project store', () => {
    expect(page).toContain(".from('projects')")
    expect(page).toContain(".from('tasks')")
    expect(page).not.toContain(".from('jobs')")
  })

  it('scopes project, task and team reads to the active business', () => {
    expect(page).toMatch(/\.from\('projects'\)[\s\S]*?\.eq\('business_id', businessId\)/)
    expect(page).toMatch(/\.from\('tasks'\)[\s\S]*?\.eq\('business_id', businessId\)/)
    expect(page).toMatch(/\.from\('staff'\)[\s\S]*?\.eq\('business_id', businessId\)/)
  })

  it('scopes project and task status writes to the active business', () => {
    expect(page).toMatch(/\.from\('projects'\)[\s\S]*?\.update\(\{ status \}\)[\s\S]*?\.eq\('business_id', businessId\)/)
    expect(page).toMatch(/\.from\('tasks'\)[\s\S]*?\.update\(\{ status \}\)[\s\S]*?\.eq\('business_id', businessId\)/)
    expect(page.match(/\.select\('id'\)\s*\.maybeSingle\(\)/g)?.length).toBe(5)
  })

  it('edits project details with tenant-scoped writes and confirmed row results', () => {
    expect(page).toContain('owner_id: projectOwnerId || null')
    expect(page).toContain('description: projectDescription.trim() || null')
    expect(page).toContain('due_date: projectDueDate || null')
    expect(page).toMatch(/\.from\('projects'\)[\s\S]*?\.update\(\{[\s\S]*?owner_id: projectOwnerId \|\| null[\s\S]*?\.eq\('id', selectedProject\.id\)[\s\S]*?\.eq\('business_id', businessId\)[\s\S]*?\.select\('id'\)[\s\S]*?\.maybeSingle\(\)/)
    expect(page).toContain('Edit project details')
    expect(page).toContain('Save details')
    expect(page).toContain('Choose an active team member as project owner')
    expect(page).toContain('team.some((member) => member.id === projectOwnerId)')
  })

  it('creates and edits project task details with active-business and project scoping', () => {
    expect(page).toContain("description: taskDescription.trim() || null")
    expect(page).toContain(".select('id,title,description,status,priority,due_date,project_id,assignee_id')")
    expect(page).toContain('Edit task title')
    expect(page).toContain('Edit task description')
    expect(page).toContain('Edit task assignee')
    expect(page).toContain('Edit task due date')
    expect(page).toContain('Edit task priority')
    expect(page).toMatch(/\.from\('tasks'\)[\s\S]*?\.update\(\{[\s\S]*?description: taskDescription\.trim\(\) \|\| null[\s\S]*?\.eq\('id', task\.id\)[\s\S]*?\.eq\('business_id', businessId\)[\s\S]*?\.eq\('project_id', selectedProject\?\.id \?\? ''\)[\s\S]*?\.select\('id'\)[\s\S]*?\.maybeSingle\(\)/)
    expect(page).toContain('Choose an active team member as task assignee')
    expect(page).toContain('team.some((member) => member.id === taskAssigneeId)')
  })

  it('reuses tenant-scoped task dependencies and prevents self, duplicate and cyclic blockers', () => {
    expect(page).toContain(".from('work_dependencies')")
    expect(page).toContain(".eq('business_id', businessId)")
    expect(page).toContain("dependent_type: 'task'")
    expect(page).toContain("prerequisite_type: 'task'")
    expect(page).toContain("That dependency would create a cycle")
    expect(page).toContain('That dependency already exists')
    expect(page).toContain('The prerequisite must belong to this project')
    expect(page).toContain('Add dependency')
    expect(page).toContain('Blocked by')
    expect(page).toContain("update({ satisfied: status === 'done' })")
    expect(page).toContain(".eq('prerequisite_id', task.id)")
    expect(page).toContain('Mark satisfied')
  })

  it('reuses canonical task comments and time logs with active-business scoping', () => {
    expect(page).toContain(".from('task_comments')")
    expect(page).toContain(".from('task_time_logs')")
    expect(page).toMatch(/\.from\('task_comments'\)[\s\S]*?\.insert\(\{ task_id: task\.id, business_id: businessId, author_id: staff\.id, body \}\)/)
    expect(page).toMatch(/\.from\('task_time_logs'\)[\s\S]*?\.insert\(\{ task_id: task\.id, business_id: businessId, staff_id: staff\.id, hours, note: draft\.note\.trim\(\) \|\| null \}\)/)
    expect(page).toContain(".eq('business_id', businessId)")
    expect(page).toContain("author_id: staff.id")
    expect(page).toContain("staff_id: staff.id")
    expect(page).toContain('Add a comment…')
    expect(page).toContain('Log time')
    expect(page).toContain('Number.isFinite(hours)')
    expect(page).toContain('actual_hours: Number(item.actual_hours ?? 0) + hours')
    expect(page).toContain('actual_hours,estimated_hours')
  })
 
  it('supports manager-led task review with feedback, reviewer attribution and rework reopening', () => {
    expect(page).toContain("review_status?: 'pending' | 'satisfactory' | 'needs_rework' | null")
    expect(page).toContain(".rpc('review_project_task'")
    expect(page).toContain('Request rework')
    expect(page).toContain('Approve task')
    expect(reviewMigration).toContain("FROM public.get_current_staff() AS s")
    expect(reviewMigration).toContain("trg_guard_project_task_review_fields")
    expect(reviewMigration).toContain("Only business owners, admins, managers or team leads may change task review fields")
    expect(reviewMigration).toContain("IF auth.uid() IS NOT NULL AND NOT EXISTS (")
    expect(reviewMigration).toContain("s.business_id = OLD.business_id")
    expect(reviewMigration).toContain("s.role = ANY(ARRAY['owner', 'admin', 'manager', 'team_lead']::TEXT[])")
    expect(reviewMigration).toContain("ARRAY['owner', 'admin', 'manager', 'team_lead']")
    expect(reviewMigration).toContain("reviewed_by = v_staff_id")
    expect(reviewMigration).toContain("reviewed_at = v_reviewed_at")
    expect(reviewMigration).toContain("SET satisfied = FALSE")
    expect(reviewMigration).toContain("GRANT EXECUTE ON FUNCTION public.review_project_task(UUID, TEXT, TEXT) TO authenticated")
  })

  it('uses the canonical accessible sheet for project details', () => {
    expect(page).toContain("import { AvenizeOverlay } from '../components/ui'")
    expect(page).toContain('kind="sheet" side="right"')
    expect(page).not.toContain('fixed inset-0 z-50')
  })

  it('creates tasks through the canonical task table and links them to the selected project', () => {
    expect(page).toContain('project_id: selectedProject.id')
    expect(page).toContain("status: 'todo'")
    expect(page).toContain("useState<ProjectTask['priority']>('medium')")
    expect(page).toContain('assignee_id: taskAssigneeId || null')
    expect(page).toContain('due_date: taskDueDate || null')
    expect(page).toContain('priority: taskPriority')
    expect(page).toContain('Choose an active team member as task assignee')
    expect(page).toContain('team.some((member) => member.id === taskAssigneeId)')
  })

  it('uses the unified workspace as Projects and preserves the specialist jobs pipeline', () => {
    expect(routes).toContain("import('./pages/ProjectsWorkspace')")
    expect(routes).toContain('path="projects" element={mg(\'projects\', <ProjectsWorkspace />)}')
    expect(routes).toContain('path="projects/jobs" element={mg(\'projects\', <ProjectsNigeria />)}')
  })
})
