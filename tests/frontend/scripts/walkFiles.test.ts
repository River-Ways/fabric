import { mkdtemp, mkdir, rm, symlink, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join, relative, sep } from 'node:path'
import { afterEach, describe, expect, it } from 'vitest'
import { walkFiles } from '../../../scripts/lib/walk-files.mjs'

describe('walkFiles', () => {
  let root: string | undefined

  afterEach(async () => {
    if (root) await rm(root, { recursive: true, force: true })
    root = undefined
  })

  it('collects matching files recursively and excludes directories', async () => {
    root = await mkdtemp(join(tmpdir(), 'avenize-walk-'))
    await mkdir(join(root, 'nested'))
    await writeFile(join(root, 'index.html'), '<html></html>')
    await writeFile(join(root, 'nested', 'index.html'), '<html></html>')
    await writeFile(join(root, 'nested', 'app.js'), 'export {}')

    const files = await walkFiles(root, (_file, entry) => entry.name === 'index.html')

    expect(files.map((file) => relative(root!, file).split(sep).join('/')).sort()).toEqual([
      'index.html',
      'nested/index.html',
    ])
  })

  it('follows directory symlinks only when explicitly requested', async () => {
    root = await mkdtemp(join(tmpdir(), 'avenize-walk-links-'))
    const target = join(root, 'target')
    await mkdir(target)
    await writeFile(join(target, 'app.js'), 'export {}')
    try {
      await symlink(target, join(root, 'linked'), 'dir')
    } catch (error) {
      if (['EPERM', 'EACCES', 'ENOSYS'].includes((error as NodeJS.ErrnoException).code ?? '')) return
      throw error
    }

    await expect(walkFiles(root, (file) => file.endsWith('app.js'))).resolves.toHaveLength(1)
    await expect(walkFiles(root, (file) => file.endsWith('app.js'), { followSymlinks: true })).resolves.toHaveLength(2)
  })

  it('prunes excluded directories without scanning their descendants', async () => {
    root = await mkdtemp(join(tmpdir(), 'avenize-walk-skip-'))
    await mkdir(join(root, 'included'))
    await mkdir(join(root, 'excluded', 'nested'), { recursive: true })
    await writeFile(join(root, 'included', 'app.js'), 'export {}')
    await writeFile(join(root, 'excluded', 'nested', 'app.js'), 'export {}')

    await expect(walkFiles(root, (file) => file.endsWith('app.js'), {
      skipDirectory: (name) => name === 'excluded',
    })).resolves.toHaveLength(1)
  })

  it('ignores missing optional roots only when requested', async () => {
    root = join(tmpdir(), `avenize-missing-${Date.now()}`)

    await expect(walkFiles(root, () => true)).rejects.toMatchObject({ code: 'ENOENT' })
    await expect(walkFiles(root, () => true, { ignoreMissing: true })).resolves.toEqual([])
  })
})
