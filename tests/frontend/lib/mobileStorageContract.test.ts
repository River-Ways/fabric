import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('mobile data protection contract', () => {
  it('does not allow Android backup of business workspace data', () => {
    const manifest = read('android/app/src/main/AndroidManifest.xml')
    expect(manifest).toMatch(/android:allowBackup="false"/)
    expect(manifest).not.toMatch(/android:allowBackup="true"/)
  })

  it('keeps analytics session identifiers in memory rather than browser storage', () => {
    const tracker = read('src/lib/eventTracker.ts')
    expect(tracker).toContain('generateSessionId')
    expect(tracker).not.toMatch(/sessionStorage|localStorage|AsyncStorage/)
  })

  it('uses a modern Android target SDK and an isolated task affinity', () => {
    const variables = read('android/variables.gradle')
    const manifest = read('android/app/src/main/AndroidManifest.xml')
    expect(variables).toMatch(/targetSdkVersion\s*=\s*(?:29|3[0-9]|[4-9][0-9])/)
    expect(manifest).toMatch(/android:targetSdkVersion="36"/)
    expect(manifest).toMatch(/android:taskAffinity=""/)
  })
})

it('filters fully and partially obscured Android touch events', () => {
  const activity = read('android/app/src/main/java/com/avenize/app/MainActivity.java');
  const activityLayout = read('android/app/src/main/res/layout/activity_main.xml');
  expect(activity).toContain('dispatchTouchEvent');
  expect(activity).toContain('FLAG_WINDOW_IS_OBSCURED');
  expect(activity).toContain('FLAG_WINDOW_IS_PARTIALLY_OBSCURED');
  expect((activityLayout.match(/android:filterTouchesWhenObscured="true"/g) || []).length).toBeGreaterThanOrEqual(2);
});
