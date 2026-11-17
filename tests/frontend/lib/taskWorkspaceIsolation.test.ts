import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const tasks = readFileSync(resolve(process.cwd(), 'src/pages/Tasks.tsx'), 'utf8')

describe('Tasks workspace isolation and mutation confirmation', () => {
  it('ignores stale workspace loads and clears prior workspace data', () => {
    const load = tasks.slice(tasks.indexOf('const loadData = useCallback'), tasks.indexOf('const resetForm'))
    expect(tasks).toContain('const loadGeneration = useRef(0)')
    expect(tasks).toContain('activeBusinessIdRef.current = staff?.business_id')
    expect(load).toContain('const generation = ++loadGeneration.current')
    expect(load).toContain('generation !== loadGeneration.current || activeBusinessIdRef.current !== businessId')
    expect(load).toContain('setTeamMembers([])')
    expect(load).toContain('setProjects([])')
  })

  it('confirms task updates changed a row before updating the UI', () => {
    const update = tasks.slice(tasks.indexOf('const updateTask = async'), tasks.indexOf('const toggleStatus'))
    expect(update).toContain(".eq('business_id', businessId)")
    expect(update).toContain(".select('id')")
    expect(update).toContain('.maybeSingle()')
    expect(update).toContain('if (!data) throw new Error')
    expect(update.indexOf('if (!data)')).toBeLessThan(update.indexOf('setTasks('))
  })

  it('confirms task deletion changed a row before removing it from the UI', () => {
    const remove = tasks.slice(tasks.indexOf('const deleteTask = async'), tasks.indexOf('const filtered'))
    expect(remove).toContain(".eq('business_id', businessId)")
    expect(remove).toContain(".select('id')")
    expect(remove).toContain('.maybeSingle()')
    expect(remove).toContain('if (!data) throw new Error')
    expect(remove.indexOf('if (!data)')).toBeLessThan(remove.indexOf('setTasks('))
  })

  it('does not apply a create result or error to a newly selected workspace', () => {
    const create = tasks.slice(tasks.indexOf('const addTask = async'), tasks.indexOf('const updateTask'))
    expect(create).toContain('const businessId = staff?.business_id')
    expect(create).toContain('if (activeBusinessIdRef.current !== businessId) return')
  })

  it('discards task-detail query results after the selected task changes or closes', () => {
    const detail = tasks.slice(tasks.indexOf('function TaskDetail'), tasks.indexOf('const addComment = async'))
    expect(detail).toContain('let cancelled = false')
    expect(detail).toContain('if (cancelled) return')
    expect(detail).toContain('return () => {')
    expect(detail).toContain('cancelled = true')
    expect(detail).toContain('}, [task.id])')
  })
})
