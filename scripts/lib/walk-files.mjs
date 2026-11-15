import { readdir } from 'node:fs/promises'
import { join } from 'node:path'

/**
 * Recursively collect files matching a predicate.
 *
 * Missing directories can be ignored for optional roots; all other filesystem
 * errors remain visible to the caller.
 */
export async function walkFiles(root, predicate, { ignoreMissing = false, includeNonFiles = true } = {}) {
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
      if (entry.isDirectory()) await visit(file)
      else if ((includeNonFiles || entry.isFile()) && predicate(file, entry)) files.push(file)
    }
  }

  await visit(root)
  return files
}
