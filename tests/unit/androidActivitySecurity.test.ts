import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const activity = readFileSync(
  resolve(process.cwd(), 'android/app/src/main/java/com/avenize/app/MainActivity.java'),
  'utf8',
)

describe('Android activity security boundary', () => {
  it('filters obscured touches at the activity window to mitigate tapjacking', () => {
    expect(activity).toContain('getWindow().getDecorView().setFilterTouchesWhenObscured(true)')
  })

  it('keeps backend authorization explicitly authoritative', () => {
    expect(activity).toContain('Server-side authorization remains authoritative')
  })
})
