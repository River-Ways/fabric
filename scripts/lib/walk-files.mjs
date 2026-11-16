import { readdir, stat } from 'node:fs/promises'
import { join } from 'node:path'

/**
 * Recursively collect files matching a predicate.
 *
 * Missing directories can be ignored for optional roots; all other filesystem
 * errors remain visible to the caller.
 */
export async function walkFiles(root, predicate, { ignoreMissing = false, includeNonFiles = true, followSymlinks = false } = {}) {
  const files = []

  async function visit(directory) {
    let entries
    try {
      entries = await readdir(directory, { withFileTypes: true })
    } catch (error) {
      if (ignoreMissing && error?.code === 'ENOENT') return
      throw error
    }

    for (const entry of entries) {
      const file = join(directory, entry.name)
      const isSymlink = entry.isSymbolicLink()
      const isDirectory = entry.isDirectory() || (followSymlinks && isSymlink && (await stat(file)).isDirectory())
      const isFile = entry.isFile() || (followSymlinks && isSymlink && (await stat(file)).isFile())
      if (isDirectory) await visit(file)
      else if ((includeNonFiles || isFile) && predicate(file, entry)) files.push(file)
    }
  }

  await visit(root)
  return files
}
