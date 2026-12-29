# omadot roadmap

## First snapshot review

- [x] Show every reviewable file before the initial commit, grouped by directory, with individual and whole-group ignore actions.
- [x] Keep Omarchy plugin source out of the snapshot; rely on the plugin URL manifest and bootstrap installer.

## 1. Remote backup and sync

- [x] Let a new project add or change an `origin` URL from the panel.
- [x] Show the current remote and whether the current branch is ahead, behind, or not connected.
- [x] Add explicit **Push** and safe **Pull** actions. Never force-push or silently merge divergent histories.
- [x] Make the first push publish the current branch and set its upstream.
- [x] Explain dirty-file and divergence blockers in plain language.
- [x] Verify push, pull, missing remote, and divergence using temporary local repositories.

## 2. Mark known-good versions with Git tags

- [x] Allow the user to mark the current commit as a known-good release.
- [x] Suggest the local date (`YYYY-MM-DD`) as the tag name, then require a second confirmation before creating it.
- [x] Explain duplicate dates and suggest a small suffix or custom name.
- [x] Show and push tags explicitly; do not tag every commit automatically.

## 3. Branch-based configuration profiles

- [x] Show the current branch and list local branches.
- [x] Create and switch branches only when tracked HOME changes are clean.
- [x] Explain that switching branches updates tracked HOME configuration.
- [x] Block a switch if Git would overwrite untracked files.
- [x] Make switching back to the main branch clear, and provide an explicit fast-forward merge-to-main path.
- [x] Keep branch behavior optional for users who only need one config.

## Later

- [x] Evaluate a lightweight per-machine pattern: named branches such as `laptop` and `desktop` hold complete HOME profiles; no overlay logic is added to the default flow.
- [x] Document that Omarchy system snapshots restore system files, while omadot versions user HOME configuration.
- [x] Keep recovery commit-based; no separate per-file restore UI is planned.

## Follow-up

- [ ] Consider guided resolution for divergent profile branches. Current merges are fast-forward only and stop safely when histories diverge.
