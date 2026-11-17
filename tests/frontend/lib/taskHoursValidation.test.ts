import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const tasks = readFileSync(resolve(process.cwd(), 'src/pages/Tasks.tsx'), 'utf8')

describe('task hour inputs preserve valid values and reject invalid numbers', () => {
  it('preserves an explicit zero estimate and rejects negative or non-finite estimates before insert', () => {
    const addTask = tasks.slice(tasks.indexOf('const addTask = async'), tasks.indexOf('const updateTask'))
    expect(addTask).toContain("const est = newEstimate.trim() === '' ? null : Number(newEstimate)")
    expect(addTask).toContain('!Number.isFinite(est) || est < 0')
    expect(addTask).toContain('estimated_hours: est,')
    expect(addTask).not.toContain('est && !isNaN(est)')
    expect(addTask.indexOf('!Number.isFinite(est)')).toBeLessThan(addTask.indexOf("from('tasks').insert"))
  })

  it('rejects non-finite and non-positive time logs before persistence', () => {
    const logTime = tasks.slice(tasks.indexOf('const logTime = async'), tasks.indexOf('const reviewTask'))
    expect(logTime).toContain('const hours = Number(logHours)')
    expect(logTime).toContain('!Number.isFinite(hours) || hours <= 0')
    expect(logTime.indexOf('!Number.isFinite(hours)')).toBeLessThan(logTime.indexOf("from('task_time_logs')"))
  })
})
