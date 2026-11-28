import { readdir, stat } from 'node:fs/promises'
import { join } from 'node:path'

/**
 * Recursively collect files matching a predicate.
 *
 * Missing directories can be ignored for optional roots; all other filesystem
 * errors remain visible to the caller.
 */
export async function walkFiles(root, predicate, { ignoreMissing = false, includeNonFiles = true, followSymlinks = false, skipDirectory = () => false } = {}) {
  const files = []

  async function visit(directory, optionalRoot = false) {
    let entries
    try {
      entries = await readdir(directory, { withFileTypes: true })
    } catch (error) {
      if (optionalRoot && ignoreMissing && error?.code === 'ENOENT') return
      throw error
    }

    for (const entry of entries) {
      const file = join(directory, entry.name)
      const target = followSymlinks && entry.isSymbolicLink() ? await stat(file) : null
      const isDirectory = entry.isDirectory() || Boolean(target?.isDirectory())
      const isFile = entry.isFile() || Boolean(target?.isFile())
      if (isDirectory) {
        if (!skipDirectory(entry.name, file, entry)) await visit(file)
      }
      else if ((includeNonFiles || isFile) && predicate(file, entry)) files.push(file)
    }
  }

  await visit(root, true)
  return files
}
