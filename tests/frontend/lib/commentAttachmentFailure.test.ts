import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

// Regression guard for a silent-failure path in the comment composer.
//
// The comment row is persisted BEFORE attachments are uploaded, so an
// attachment failure happens after a successful write. The original code threw
// straight into a catch that only called console.error: the user saw no error
// and no success, their text stayed in the box, and the next click posted a
// duplicate comment. A 10 MB file also aborted the whole batch, discarding
// every remaining attachment without saying so.
//
// The fix reports what happened per file, keeps the successful uploads, removes
// a storage object whose database link failed (so it is not orphaned), and
// tells the user the comment itself survived.
const ROOT = join(__dirname, '..', '..', '..')
const COMPOSER = join(ROOT, 'src', 'pages', 'CommentsAndTimeline.tsx')

function source(): string {
  return readFileSync(COMPOSER, 'utf8')
}

describe('comment attachment failure reporting', () => {
  it('does not abort the batch on an oversized file', () => {
    const body = source()
    const oversized = body.slice(body.indexOf('10 MB comment attachment limit'))
    // A `throw` here would abandon every remaining file in the loop.
    expect(oversized.slice(0, 120)).toContain('continue')
    expect(oversized.slice(0, 120)).not.toContain('throw new Error')
  })

  it('isolates each attachment so one failure does not discard the others', () => {
    const body = source()
    // The orphan-cleanup for a failed attachment must live inside a catch, so a
    // single failure is handled in place instead of aborting the whole batch.
    const removeAt = body.indexOf(".remove([storagePath])")
    expect(removeAt).toBeGreaterThan(-1)
    expect(body.lastIndexOf('catch', removeAt)).toBeGreaterThan(-1)
  })

  it('removes the uploaded object when the database link fails', () => {
    // Otherwise the storage write succeeds and nothing references it forever.
    expect(source()).toMatch(/storage\s*\.from\('files'\)\.remove\(\[storagePath\]\)/)
  })

  it('surfaces a partial success instead of reporting nothing', () => {
    const body = source()
    expect(body).toMatch(/Comment posted, but/)
    expect(body).toMatch(/showToast\(`Comment posted, but/)
  })

  it('reports a failed comment write rather than only logging it', () => {
    const body = source()
    // The toast call wraps the message, so it precedes it on the line.
    const line = body
      .split('\n')
      .find((l) => l.includes('Your comment could not be posted'))
    expect(line, 'a user-visible failure message must exist').toBeDefined()
    expect(line).toMatch(/showToast/)
  })

  it('no longer leaves the composer catch as console-only', () => {
    const body = source()
    const catchIndex = body.lastIndexOf('Failed to add comment:')
    expect(catchIndex).toBeGreaterThan(-1)
    // The toast must appear inside the same catch block, after the log.
    expect(body.slice(catchIndex, catchIndex + 400)).toMatch(/showToast/)
  })
})
