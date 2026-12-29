# omadot

omadot adds a dotfiles setup flow to the Omarchy bar. Add the plugin, then open its bar icon: it offers a new project or a safe connection to an existing Git repository. The CLI is installed to `~/.local/bin/omadot` automatically when the shell loads the plugin.

## Install

```sh
omarchy plugin add <plugin-git-url> --enable --yes
```

The service places omadot on the right side of the bar if it is not already there, and installs the CLI automatically. On first use, the panel checks for Git and Gitleaks. If either is missing, choose **Install requirements**; omadot opens Omarchy’s package installer for you. No separate `omadot init`, manual CLI copy, or bar placement command is needed.

## First use

Choose one path in the panel:

- **Start a new dotfiles project** asks where to create the bare repository (default `~/.dotfiles`). It creates the repository without checking out or changing HOME files. Every reviewable file appears below, grouped by directory. Expand a group to review or ignore individual files, or ignore the entire group, then choose **Create first commit**. Omadot omits plugin source directories and records installed plugin URLs in its plugin manifest instead. The commit title is today’s date; AI writes the body when available, otherwise omadot uses a changed-file summary.
- **Use an existing project** asks for a Git URL and destination folder. It clones the repository as a bare repo and does not check files out. The review shows matching, missing, and conflicting files. **Keep my copy** stages the existing HOME version. **Install repo copy** first saves an existing file under `~/.local/state/omadot/backups/`, then installs the repository version. Unsupported symlink or directory cases stay untouched for manual handling.

Omadot uses its own excludes, not `~/.gitignore`, for the initial review. It omits plugin source, caches, tool/package stores, personal media and document folders, common credentials, SSH host/key files, and Gemini session data. Scanning stops at 20,000 filesystem entries, 5,000 review files, or 256 MiB, and the initial commit stays disabled until any stopped folder is excluded. Individual files over 20 MiB are left out and counted in the panel. Gitleaks scans staged content before omadot commits. The generated hook also scans `dot` commits and refreshes manifests only after omadot has established ownership; existing metadata files are preserved.

The first snapshot review is a collapsed folder tree: open folders to browse subfolders and files, or exclude a whole folder before committing. Status scans read omadot's local exclude rules once per scan.

## Daily use

The bar icon shows setup needed, pending changes, or a commit error. The panel has Changes, Commit, and Settings sections. From Changes, inspect a diff, stage a file, ignore a new file, or discard a tracked change. From Commit, review an AI summary or write a custom message, then commit and optionally push.

## Remote backup

Open Settings to add an `origin` URL, see whether the current branch is ahead or behind, and explicitly push or pull. The first push publishes the current branch and sets its upstream. Pull requires a clean HOME work tree and only accepts a fast-forward; it stops rather than force-pushing or resolving divergent history for you.

## Known-good versions and profiles

In Settings, **Mark this commit** proposes today’s date as a Git tag. Confirm the tag name before creation; if the date already exists, use a suffix such as `2026-12-29-2` or enter another name. Push tags separately.

Branches are complete HOME configuration profiles. Create a branch to try a different Omarchy setup, then switch back when you want the other config. A switch updates tracked HOME files and requires tracked changes to be committed first. Git blocks switches that would overwrite untracked files. **Merge current into main** is available for a fast-forward merge; divergent histories are left for manual resolution. For machine-specific setups, use a named branch such as `laptop` or `desktop`; omadot does not layer machine overrides over a shared branch.

The same actions are available from the CLI:

```sh
omadot tag-create                 # proposes today's date
omadot tag-push
omadot branch-create laptop
omadot branch-switch main
omadot branch-merge-main          # from a profile branch
```

Omarchy system snapshots remain useful alongside this: they roll back system files, while Git commits and tags version the configuration files in HOME.

Run the CLI directly when useful:

```sh
omadot status
omadot add .config/hypr/hyprland.conf
omadot ignore .config/example/cache.json
omadot stage
omadot summary
omadot commit --title "2026-12-29" --body "Review and describe the changes"
```

## AI and scheduled commits

Settings are stored in `~/.config/omadot/config.json` with mode `0600`. Providers include auto-detect, Ollama, Gemini CLI/API, Claude CLI/API, Codex, `sgpt`, `llm`, OpenAI, xAI, and a custom command that reads stdin. API keys are read from `GEMINI_API_KEY`, `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, and `XAI_API_KEY`; keys are never written to config. If no provider works, commit summaries fall back to `git diff --stat`.

Choose Off, Daily, Weekly, or Monthly and a local time in Settings. The service checks once per minute, stages tracked modifications, creates a dated commit, optionally pushes, and sends a desktop notification. Scheduled state and errors are stored under `~/.local/state/omadot/`.

## Secret scan hook

The panel reports whether the `dot` pre-commit hook is active. Setup creates the hook only when there isn’t one already; an existing hook or hook symlink is preserved. Omadot’s own commit command always runs Gitleaks even when another hook already exists. For a new project, the hook records package/plugin manifests on its first commit, then refreshes those files before ordinary `dot commit` commands.

## Fresh machine bootstrap

The optional `bootstrap.sh` restores an already initialized private dotfiles repository:

```sh
bash ~/bootstrap.sh git@github.com:YOUR_ACCOUNT/YOUR_PRIVATE_DOTFILES.git
```

Pass the private SSH URL as the argument or `DOTFILES_REPO_URL`. Set `OMADOT_PLUGIN_URL` if the plugin source is in another repository. Bootstrap backs up colliding files before checkout and asks pacman/yay to restore recorded packages.

## Remove

```sh
omarchy plugin remove local.omadot --yes
rm -f ~/.local/bin/omadot
```

Removing the plugin does not remove your dotfiles repository, HOME files, or backups. To remove the generated hook, remove `hooks/pre-commit` from the selected bare repository only if it contains the `omadot-managed-hook` marker.
