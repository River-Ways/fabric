#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { spawnSync } from 'node:child_process'
import { evaluateGodmodeAction } from './godmode-autonomy-policy.mjs'
import { commandForGodmodeTask, validateGodmodeCheckoutBranch, validateGodmodeTask } from './godmode-task-runner-lib.mjs'

const requestPath = process.argv[2]
if (!requestPath || process.argv.length !== 3 || requestPath === '--help') {
  process.stderr.write('Usage: node scripts/godmode-task-executor.mjs path/to/task.json\n')
  process.exit(2)
}
try {
  const task = JSON.parse(await readFile(requestPath, 'utf8'))
  const validation = validateGodmodeTask(task)
  if (!validation.valid) {
    process.stdout.write(`${JSON.stringify({ status: 'DENIED', errors: validation.errors })}\n`)
    process.exit(4)
  }
  const checkout = spawnSync('git', ['branch', '--show-current'], { encoding: 'utf8', shell: false })
  if (checkout.error) throw checkout.error
  const branchValidation = validateGodmodeCheckoutBranch(task, checkout.status === 0 ? checkout.stdout.trim() : '')
  if (!branchValidation.valid) {
    process.stdout.write(`${JSON.stringify({ status: 'DENIED', errors: branchValidation.errors })}\\n`)
    process.exit(4)
  }
  const policy = JSON.parse(await readFile(new URL('../policy/godmode-autonomy-policy.json', import.meta.url), 'utf8'))
  const decision = evaluateGodmodeAction(policy, task)
  if (!decision.allowed) {
    process.stdout.write(`${JSON.stringify(decision)}\n`)
    process.exit(decision.status === 'APPROVAL REQUIRED' ? 3 : 4)
  }
  const command = commandForGodmodeTask(task)
  const result = spawnSync(command.executable, command.args, {
    cwd: process.cwd(),
    encoding: 'utf8',
    shell: false,
    stdio: 'inherit',
  })
  if (result.error) throw result.error
  process.exit(Number.isInteger(result.status) ? result.status : 5)
} catch (error) {
  process.stderr.write(`Godmode task failed: ${error instanceof Error ? error.message : 'unknown error'}\n`)
  process.exit(5)
}
