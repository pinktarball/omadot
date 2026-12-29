# Project Specification: `omadot` — Omarchy Dotfiles Manager Plugin & CLI

Build a complete, production-ready Omarchy Shell plugin named **`omadot`** (short for *Omarchy Dotfiles*), along with its companion CLI (`bin/omadot`) and a fresh-machine bootstrap script (`~/bootstrap.sh`), to visually and programmatically manage my `$HOME` dotfiles using a bare Git repository (`~/.dotfiles`).

---

## 1. Omarchy Plugin Architecture & Standards (`omadot`)
Follow the official Omarchy 4.5+ / Quattro shell plugin specification:
- **Repository Root Structure:**
  - `manifest.json` (`schemaVersion: 1`, `id: "local.omadot"`, `name: "omadot"`, `version: "1.0.0"`, `author`, `license: "MIT"`, `description: "Visual and CLI dotfiles manager for Omarchy using a bare Git repository"`)
  - `kinds`: `["bar-widget", "panel", "service"]`
  - `entryPoints`: `{ "barWidget": "BarWidget.qml", "panel": "Panel.qml", "service": "Service.qml" }`
  - `barWidget`: `{ "displayName": "omadot", "category": "System", "allowMultiple": false, "defaultSection": "right" }`
  - `README.md` (with install, usage, dependencies, and removal instructions) and `LICENSE`
  - **No symlinks** anywhere inside the plugin repository (Omarchy's validator rejects symlinks).
- **QML & Shell Integration:**
  - Inspect existing built-in plugins in `/usr/share/omarchy/shell/plugins/` (or `~/.local/share/omarchy/shell/plugins/`) first so you match the exact QML imports, theme tokens, and conventions used on this system.
  - Support both horizontal and vertical bars (`root.vertical`, `root.fixedEdge`, `root.underFullscreen`) and use `bar.requestPopout(owner)` / `bar.releasePopout(owner)` and `bar.showTooltip` / `bar.hideTooltip` properly.
  - Use a background `Service.qml` (with `keepLoaded: true` in `manifest.json`) to handle file-change polling, scheduled commits, and exposing state to `BarWidget.qml` and `Panel.qml`.
  - Include a companion CLI script (`bin/omadot`, installed/linked to `~/.local/bin/omadot` during setup) that both the user and QML `Process` calls can invoke cleanly with `--json` output where appropriate.
- **Validation Requirement:**
  - Before finishing, validate the plugin with `omarchy plugin validate .` and `qmllint -I "$OMARCHY_PATH/shell" *.qml` and fix all warnings or errors.

---

## 2. Core Bare Git Repository & CLI Setup (`~/.dotfiles`)
- **Bare Repo Architecture:**
  - Git directory: `$HOME/.dotfiles`
  - Work tree: `$HOME`
  - Configure `git --git-dir="$HOME/.dotfiles" --work-tree="$HOME" config --local status.showUntrackedFiles no`
- **Shell Alias (`dot`):**
  - Automatically configure `alias dot='/usr/bin/git --git-dir=$HOME/.dotfiles/ --work-tree=$HOME'` in `~/.bashrc` (and `~/.zshrc` if present) if not already present.
- **Excludes (`~/.dotfiles/info/exclude`):**
  - Exclude `.config/omarchy/plugins/*` so third-party Omarchy plugins (and `omadot` itself) are never treated as Git submodules.
  - Exclude common credential, session, and cache patterns by default:
    - `*auth*`, `*token*`, `*secret*`, `*credential*`, `*.pem`, `*.key`
    - `.ssh/id_*`, `.ssh/known_hosts`
    - `.gemini/oauth_creds.json`, `.gemini/google_accounts.json`, `.gemini/tmp/`, `.gemini/history/`
  - Support appending user-ignored paths via the UI ("Ignore" button) directly into `~/.dotfiles/info/exclude`.

---

## 3. Pluggable AI Commit Summary Engine
Make the AI diff-summarizer completely provider-agnostic and configurable from the `omadot` Settings UI and CLI config (`~/.config/omadot/config.json`):
- **Auto-Detection & Built-in Omarchy Integration:**
  - Check if Omarchy ships any native AI CLI wrappers/env vars (e.g., `omarchy-ai` or configured system AI tools) and auto-detect installed CLI agents (`gemini`, `claude`, `codex`, `sgpt`, `llm`, `ollama`) on first run.
- **Supported AI Backends (selectable in UI dropdown):**
  1. **Auto-Detect (First available CLI / Omarchy default)**
  2. **Local Ollama** (configurable model name, e.g., `qwen2.5-coder:7b` or `llama3.2`, invoked via `ollama run <model>`)
  3. **Gemini** (via `gemini` CLI or Google Gemini REST API using `$GEMINI_API_KEY` + `curl`/`jq`)
  4. **Claude / Anthropic** (via `claude` CLI or Anthropic Messages API using `$ANTHROPIC_API_KEY` + `curl`/`jq`)
  5. **ChatGPT / OpenAI** (via `codex`/`openai` CLI or OpenAI Chat Completions API using `$OPENAI_API_KEY` + `curl`/`jq`)
  6. **Grok / xAI** (via xAI OpenAI-compatible API endpoint `https://api.x.ai/v1/chat/completions` using `$XAI_API_KEY` + `curl`/`jq`)
  7. **Custom Shell Command** (any user-supplied command that reads the prompt/diff from `stdin` and outputs the commit summary to `stdout`)
  8. **Offline / Heuristic Fallback** (if no AI backend is configured or reachable, generates a clean bulleted list of changed files and line stats from `git diff --stat`)
- **Security Note for API Keys:** Never store API keys inside tracked dotfiles; read them from standard environment variables (`GEMINI_API_KEY`, `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `XAI_API_KEY`) or an untracked env file excluded from Git.
- **Prompt Design:** Send a focused system prompt asking for a concise, 3–6 bullet summary of what configuration or behavior changed in the staged `git diff` (ignoring whitespace noise), without markdown code fences.

---

## 4. Change Detection & Visual Taskbar UI (`BarWidget.qml` + `Panel.qml`)
- **Taskbar Widget (`BarWidget.qml`):**
  - Displays a clean Nerd Font icon indicating `omadot` sync status (clean, uncommitted changes pending, or commit/push error) with a badge count of pending changes and a hover tooltip summary.
  - Clicking toggles `Panel.qml`.
- **Interactive Popout Panel (`Panel.qml`):**
  - **1. Modified Tracked Files Section:**
    - Lists all tracked files that have uncommitted modifications (`dot status --porcelain`).
    - Allows inspecting a quick diff preview and staging/reverting individual files.
  - **2. New / Untracked Files & Directories Watcher:**
    - Scans key configuration roots (`~/.config/*`, `~/.gemini/*`, `~/.claude/*`, `~/.local/bin/*`, and top-level dotfiles `~/.*`) against `~/.dotfiles/info/exclude` and Omarchy's default config templates (`/usr/share/omarchy/config` or `~/.local/share/omarchy/config`) to surface newly created or untracked config files/directories.
    - Each discovered item has two action buttons:
      - **[Add]**: Runs `dot add <path>` so it becomes tracked.
      - **[Ignore]**: Appends `<relative-path>` to `~/.dotfiles/info/exclude` so it disappears from the list permanently.
  - **3. Manual Commit & AI Summary Workflow:**
    - **"Generate AI Summary" button**: Pipes the staged diff (`dot diff --cached`, or stages modified tracked files first if nothing is staged) to the active AI backend.
    - Populates an editable commit title (`<YYYY-MM-DD>`) and an editable multi-line description box with the AI-generated summary so I can review and edit before committing.
    - **"Custom Message" mode**: Allows typing a completely custom commit title and body without invoking AI.
    - **"Commit & Push" button**: Executes `dot commit -m "<title>" -m "<body>"` and optionally `dot push` (configurable toggle).
  - **4. Schedule & Settings Tab/Section:**
    - Configure automated scheduled commits: **Off**, **Daily**, **Weekly**, or **Monthly** (plus preferred time of day).
    - Select the **AI Provider**, **Model**, or **Custom CLI Command**, with a **"Test AI"** button to verify it works.
    - Toggle auto-push on scheduled commits and display last commit timestamp, status, and any `gitleaks` or `push` error output.

---

## 5. Scheduled Commits Engine
- Implement scheduled commits reliably via a persistent timer in `Service.qml` (with last-run state saved in `~/.local/state/omadot/state.json`) and/or a `systemd --user` timer unit (`omadot-commit.timer`).
- When triggered:
  1. Checks if there are any modified tracked files (`dot status --porcelain`). If clean, skips silently.
  2. Stages modified tracked files (`dot add -u`).
  3. Generates a concise summary of the staged diff using the configured AI backend (falling back gracefully if offline).
  4. Commits using:
     `dot commit -m "$(date +%Y-%m-%d)" -m "<AI generated summary>"`
  5. Pushes to `origin` if auto-push is enabled, and sends a desktop notification (`notify-send -a omadot`) on success or failure (e.g., if `gitleaks` blocks the commit).

---

## 6. Git Pre-Commit Hooks (`~/.dotfiles/hooks/pre-commit`)
Create a unified, executable `~/.dotfiles/hooks/pre-commit` script that runs two steps in order on every commit:
1. **Auto-Update Package & Plugin Manifests:**
   - Generates `~/.local/share/dotfiles-meta/pkglist.txt` via `pacman -Qqen`
   - Generates `~/.local/share/dotfiles-meta/aurlist.txt` via `pacman -Qqem`
   - Generates `~/.local/share/dotfiles-meta/omarchy-plugins.json` via `omarchy plugin list --json`
   - Automatically runs `git --git-dir="$HOME/.dotfiles" --work-tree="$HOME" add ~/.local/share/dotfiles-meta` so the updated manifests are included in the current commit.
2. **Secret & Credential Protection (`gitleaks`):**
   - Runs `gitleaks protect --staged --verbose --redact`.
   - If `gitleaks` detects any secret or exits non-zero, immediately aborts the commit and surfaces the redacted warning output to both the CLI and the `omadot` UI.

---

## 7. Fresh Machine Bootstrap Script (`~/bootstrap.sh`)
Create a self-contained, idempotent `~/bootstrap.sh` script (tracked in `~/.dotfiles`) designed to replicate my entire environment on a brand-new Omarchy machine from my **private** Git repository:
1. Verifies prerequisites (`git`, `jq`, `curl`, `gitleaks`, SSH agent / GitHub SSH access) and prompts clearly if SSH keys need to be added before cloning the private repo.
2. Clones the bare repository (`git clone --bare <PRIVATE_REPO_URL> "$HOME/.dotfiles"`), configures `status.showUntrackedFiles no`, sets up the `dot` alias in `~/.bashrc`, and writes `~/.dotfiles/info/exclude` and `~/.dotfiles/hooks/pre-commit`.
3. Safely backs up any colliding stock Omarchy files to `~/.dotfiles-backup/` and runs `dot checkout`.
4. Installs all native packages from `~/.local/share/dotfiles-meta/pkglist.txt` (`sudo pacman -Syu --needed --noconfirm - < ...`) and AUR packages from `aurlist.txt` (`yay -S --needed --noconfirm - < ...`).
5. Reads `~/.local/share/dotfiles-meta/omarchy-plugins.json` and reinstalls all non-builtin plugins via `omarchy plugin add <url> --enable --yes`, **specifically ensuring `omadot` itself is installed and enabled** so the taskbar UI is immediately available after shell reload (`omarchy-shell shell rescanPlugins`).

---

## Deliverables
1. The complete `omadot` Omarchy plugin directory (`manifest.json`, `BarWidget.qml`, `Panel.qml`, `Service.qml`, settings/config handling, `README.md`, `LICENSE`).
2. The helper CLI (`bin/omadot`) that handles repo initialization, status/untracked discovery, multi-provider AI diff summarization, hook installation, and scheduled execution.
3. The `~/bootstrap.sh` script for fresh machine provisioning.
4. Step-by-step instructions for initializing my local repo, adding `omadot` via `omarchy plugin add`, and testing the hooks and UI.
