import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/CommentsAndTimeline.tsx', 'utf8')

function section(start: string, end?: string) {
  const from = source.indexOf(start)
  const to = end ? source.indexOf(end, from + start.length) : source.length
  if (from < 0 || to < 0) throw new Error(`Missing comments section: ${start}`)
  return source.slice(from, to)
}

describe('Comments and timeline tenant boundaries', () => {
  it('scopes comment edits to the active business and author', () => {
    expect(section('const editComment', 'const deleteComment')).toMatch(/if \(!staff\?\.business_id \|\| !staff\.user_id \|\| !isOwnComment\(comment\)\) return/)
    expect(section('const editComment', 'const deleteComment')).toMatch(/\.eq\('business_id', staff\.business_id\)[\s\S]*?\.eq\('user_id', staff\.user_id\)/)
  })

  it('scopes comment deletion to the active business and author', () => {
    expect(section('const deleteComment', '// Handle keyboard')).toMatch(/\.eq\('business_id', staff\.business_id\)[\s\S]*?\.eq\('user_id', staff\.user_id\)/)
  })

  it('scopes reactions to the active business and checks update errors', () => {
    expect(section('async function handleReaction', 'const activityIcons')).toMatch(/\.eq\('business_id', staff\.business_id\)/)
    expect(section('async function handleReaction', 'const activityIcons')).toMatch(/if \(error\) throw error/)
  })

  it('scopes comments, timeline and attachments reads to the active business', () => {
    expect(section('async function loadData', 'async function handleSubmitComment')).toMatch(/\.from\('comments'\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/)
    expect(section('async function loadData', 'async function handleSubmitComment')).toMatch(/\.from\('activity_timeline'\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/)
    expect(section('async function loadData', 'async function handleSubmitComment')).toMatch(/\.from\('comment_attachments'\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/)
  })
})
