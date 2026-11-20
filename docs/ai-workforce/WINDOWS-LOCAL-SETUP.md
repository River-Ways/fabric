# Avenize free-first Windows AI workforce setup

Status: implementation kit prepared; local installation and agent smoke test still require execution on the user's Windows PC.

## Chosen architecture

- **Ollama** runs local models on the Windows workstation. Keep its API on 127.0.0.1:11434; do not expose it to the LAN or internet.
- **OpenCode** is the local coding-agent runtime. It discovers local Ollama models and provides tool-using coding sessions.
- **Paperclip** is the local workforce control plane. Run it in local trusted mode on loopback at http://127.0.0.1:3100.
- **Avenize's existing harness and control-plane scripts** remain the engineering gates. Do not replace them.
- **AG-UI is deferred** until the first agent completes a real task. Paperclip's own dashboard is enough for the first activation; this avoids building a second dashboard before the runtime works.

## Why this is the best free-first route

The software stack is open source or free to self-host. Inference is local, so there is no model API bill. The real costs are electricity, hardware wear, storage and the time needed to maintain the workstation. Local model speed and coding quality depend on RAM, GPU and VRAM.

Paperclip supports Windows as a local host, but its native Paperclip Runner does not run on Windows. Use the legacy opencode_local adapter on this Windows host. Paperclip's documentation identifies OpenCode as a local adapter and explains that Windows uses the Legacy runner. Do not select paperclip_runner on this Windows machine.

## Requirements

- Windows 10 22H2 (build 19045+) or Windows 11.
- Node.js 24+ and npm.
- Ollama for Windows.
- OpenCode CLI (opencode-ai package).
- Paperclip local install.
- Git and a local Avenize checkout for coding work.
- Recommended: 16 GB RAM minimum for small models; 32 GB+ and a supported GPU are better for sustained coding. Model selection must follow measured hardware capacity.

## Install and verify

Open PowerShell in the Avenize repository and run:

~~~powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\ai-workforce\bootstrap-windows-local.ps1 -InstallOllama -InstallOpenCode -InstallPaperclip -PullModel
~~~

The script selects qwen3:8b when system RAM is at least 20 GB and qwen3:4b otherwise. You can override this with -Model "model-tag". The model pull is several GB and requires internet access once; inference is local afterwards.

If Node.js 24+ is missing, install the current Node.js 24 LTS release, open a new PowerShell window, and rerun the script. The script does not change billing, deploy, migrate, merge, push, or configure production secrets.

Ollama for Windows runs natively and exposes its API at http://localhost:11434. OpenCode discovers models from the local Ollama service. Paperclip's local onboarding starts the control plane at http://localhost:3100.

## Connect the first coding agent

1. Open http://127.0.0.1:3100.
2. Create the Avenize company and set its goal to: “Deliver verified Avenize improvements through isolated development workspaces. Never perform unapproved production actions.”
3. Create one Engineering agent using the **OpenCode local** adapter (opencode_local).
4. Choose an installed model from the opencode models command, using its exact ollama/model-tag identifier.
5. Set dangerouslySkipPermissions to false. Do not use full-auto permission bypass.
6. Give it a local Git checkout and an isolated branch/worktree. Do not put production credentials in its environment.
7. Assign the smoke-test task below before creating more agents.

### First-agent smoke test

> Read .agents/AGENT_ENGINEERING_HARNESS.md, governance/AVENIZE-INTELLIGENCE-CONSTITUTION.md, and package.json. Report the current branch and HEAD SHA. Run npm run avenize:harness. Do not edit files, access production, use deployment tools, run migrations, push, merge, or change billing. Return the command output, exit code, and unresolved blockers. Do not claim a test passed unless you ran it.

The agent is operational only when Paperclip records a completed run, OpenCode invokes the local model successfully, and the harness result is attached to the task. A green setup script alone is not proof of a working agent.

## Autonomy and approval boundaries

### Allowed without production approval

- Read the repository and documentation.
- Create isolated development branches and worktrees.
- Edit code and documentation in the isolated workspace.
- Run local unit tests, type checks, lint, builds and security scans.
- Fix failures and prepare draft pull requests.
- Produce research with citations and evidence.

### Always require explicit human approval

- Production deployments or Cloudflare production changes.
- Production database writes or migrations.
- Merges/releases and pushes to protected branches.
- Billing, subscriptions, payment changes or live transactions.
- Changes to production credentials, secrets, access policies or security controls.
- Actions that affect customers or send external communications.

Use separate workspaces for authoring and independent review. The author must not certify their own work. Keep a maximum of four active workstreams.

## Troubleshooting and limits

- If the local model is slow, use a smaller model or reduce concurrency. Do not add cloud inference automatically.
- If OpenCode cannot see Ollama models, verify ollama list, http://127.0.0.1:11434/api/tags, then run opencode models.
- If Paperclip cannot launch OpenCode, verify opencode --version, the Windows PATH, and the configured opencode_local adapter.
- Keep Paperclip local and loopback-only. Do not port-forward or publish it through Cloudflare Tunnel.
- Local-only inference does not make agent actions safe by itself. Tool permissions, repository isolation and approval gates remain mandatory.
- The first deployment is intentionally one coding agent. Add QA, research and design agents only after the first task completes successfully and the available hardware supports parallel model loads.

## Evidence checklist

- [ ] Windows version and RAM detected.
- [ ] Ollama local API responds.
- [ ] At least one local completion model is installed.
- [ ] OpenCode lists the local Ollama model.
- [ ] Paperclip opens on loopback.
- [ ] Paperclip opencode_local agent completes a test assignment.
- [ ] Avenize harness command completes and its actual result is recorded.
- [ ] No production credentials are available to the agent.
- [ ] Approval gates are configured and tested.
