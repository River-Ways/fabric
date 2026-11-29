import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

// Regression guard for a production data-loss defect.
//
// The Profile form's HR-only fields (`date_of_birth`, `emergency_contact`) are
// not in the readable `staff` row — the `authenticated` role holds no SELECT on
// them (migration zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql), so
// they load from the self-scoped `staff_hr_sensitive()` RPC. The form's own
// state for those fields starts empty.
//
// The defect: the load ignored the RPC error. When the RPC is unavailable
// (migration not applied — the live state), the fields stayed empty and the
// save handler wrote `date_of_birth: '' || null` and `emergency_contact: '' ||
// null` back over the stored values. Opening Profile and pressing Save erased
// both columns, silently, for any member who had filled them in.
//
// The contract below is what makes that impossible: the field is only submitted
// when it was actually read.
const ROOT = join(__dirname, '..', '..', '..')
const read = (rel: string) => readFileSync(join(ROOT, rel), 'utf8')

function profileSubmitHandler(src: string): string {
  const start = src.indexOf('const handleProfileSubmit')
  expect(start, 'handleProfileSubmit must exist').toBeGreaterThan(-1)
  const end = src.indexOf('\n  }', src.indexOf('setProfileLoading(false)', start))
  return src.slice(start, end < 0 ? undefined : end)
}

function hrLoadEffect(src: string): string {
  const start = src.indexOf("supabase.rpc('staff_hr_sensitive'")
  expect(start, 'the HR load must call staff_hr_sensitive').toBeGreaterThan(-1)
  // widen to the enclosing effect
  const open = src.lastIndexOf('useEffect', start)
  const close = src.indexOf('\n  }, [staff?.id])', start)
  return src.slice(open, close < 0 ? undefined : close)
}

describe('Profile HR fields cannot be erased by a failed read', () => {
  const src = read('src/pages/Profile.tsx')

  it('tracks whether the HR read actually succeeded', () => {
    expect(src).toMatch(/const \[hrLoaded, setHrLoaded\] = useState\(false\)/)
    expect(src).toMatch(/const \[hrLoadFailed, setHrLoadFailed\] = useState\(false\)/)
  })

  it('inspects the RPC error instead of destructuring only { data }', () => {
    const effect = hrLoadEffect(src)
    // The old defect shape was `.then(({ data }) => ...)`.
    expect(effect).not.toMatch(/\.then\(\(\{\s*data\s*\}\)\s*=>/)
    expect(effect).toMatch(/\.then\(\(\{\s*data,\s*error\s*\}\)/)
    expect(effect).toMatch(/if \(error\)/)
  })

  it('marks the read failed and does not set hrLoaded on error', () => {
    const effect = hrLoadEffect(src)
    const errorBranch = effect.slice(effect.indexOf('if (error)'))
    expect(errorBranch).toMatch(/setHrLoadFailed\(true\)/)
    expect(errorBranch).toMatch(/return/)
    // hrLoaded must be set only after a successful read.
    const beforeError = effect.slice(0, effect.indexOf('if (error)'))
    expect(beforeError).not.toMatch(/setHrLoaded\(true\)/)
  })

  it('submits the HR columns only when the read succeeded', () => {
    const handler = profileSubmitHandler(src)
    expect(handler).toMatch(/if \(hrLoaded\) \{/)
    const guarded = handler.slice(handler.indexOf('if (hrLoaded)'))
    expect(guarded).toMatch(/update\.date_of_birth = /)
    expect(guarded).toMatch(/update\.emergency_contact = /)
    // The columns must NOT appear in the unconditional object literal.
    const literal = handler.slice(handler.indexOf('const update'), handler.indexOf('if (hrLoaded)'))
    expect(literal).not.toMatch(/date_of_birth/)
    expect(literal).not.toMatch(/emergency_contact/)
  })

  it('tells the user the fields were not loaded rather than failing silently', () => {
    expect(src).toMatch(/hrLoadFailed &&/)
    expect(src).toContain('could not be loaded')
  })

  it('disables the fields so a stale empty value cannot be typed over', () => {
    expect(src.match(/disabled=\{hrLoadFailed\}/g)?.length).toBe(2)
  })
})
