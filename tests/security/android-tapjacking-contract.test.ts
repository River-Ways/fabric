import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('Android native tapjacking and task-hijacking boundary', () => {
  const activity = readFileSync('android/app/src/main/java/com/avenize/app/MainActivity.java', 'utf8')
  const manifest = readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8')
  const gradle = readFileSync('android/app/build.gradle', 'utf8')

  it('filters fully and partially obscured touch events', () => {
    expect(activity).toContain('setFilterTouchesWhenObscured(true)')
    expect(activity).toContain('MotionEvent.FLAG_WINDOW_IS_OBSCURED')
    expect(activity).toContain('MotionEvent.FLAG_WINDOW_IS_PARTIALLY_OBSCURED')
    expect(activity).toContain('Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q')
    expect(activity).toContain('return true')
  })

  it('keeps the exported deep-link activity on a modern target SDK and isolated task affinity', () => {
    expect(gradle).toMatch(/targetSdkVersion\s+36/)
    expect(manifest).toContain('android:launchMode="singleInstance"')
    expect(manifest).toContain('android:taskAffinity=""')
    expect(manifest).toContain('android:exported="true"')
  })
})
