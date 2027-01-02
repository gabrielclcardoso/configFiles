---
name: dotfiles-sync
description: >-
  Sync, reconcile, and apply Omarchy/Arch dotfiles between desktop and laptop via
  /home/gcorreia/Work/personal/configFiles. Use when syncing configs across machines,
  resolving broken symlinks in ~/.config/omarchy/shell.json or ~/.config/mise/config.toml,
  adding packages/tools to dotfiles, or committing configuration changes.
---

# Dotfiles Sync Workflow

This workflow keeps desktop and laptop synchronized through `/home/gcorreia/Work/personal/configFiles` on a single `master` branch without clobbering newer app-mutated configs or machine-local settings.

## Core Rules

1. **Never run `./setup.sh` blindly before `./import.sh`.**
   `omarchy-shell` (`atomicWrites: true`) and `mise` (`mise use` / `unuse`) replace symlinks with regular files when saving changes. Running `setup.sh` first moves those regular files to `~/.config/dotfiles_backup_*` and overwrites them with potentially older repo copies.
2. **Respect the four config buckets:**
   - **Symlinked shared configs:** `hypr/{hyprland,input,bindings}.lua`, `kitty/`, `nvim/`, `git/`, `environment.d/90-gcr-ssh-agent.conf`, `.bash_aliases`, `.XCompose`, `electron-flags.conf`, `tensaku/`, `omarchy/shell.toml`, `omarchy/b3-tracker.json`, `omarchy/defaults/agent`, `omarchy/themes/*`, `omarchy/plugins/*`, `gemini/AGENTS.md`.
   - **Copied global skills:** `gemini/skills/*`, `.agents/skills/dotfiles-sync` (copied into `~/.gemini/config/skills/` and `~/.agents/skills/` by `./setup.sh` rather than symlinked, so Antigravity's cross-repo read boundary never blocks global skills).
   - **App-mutated shared configs:** `omarchy/shell.json`, `mise/config.toml`. Always inspect diffs between `~/.config/...` and the repo before syncing.
   - **Machine-local (untracked):** `~/.config/hypr/monitors.lua`, `~/.config/hypr/looknfeel.lua`, `~/.config/hypr/autostart.lua`, `~/.bash_secrets`, `~/.local/state/omarchy/`.
3. **Keep mise tools intentional:**
   Omarchy's `/etc/mise/conf.d/omarchy-tools.toml` no longer declares lazy mise tools (CLI tools like `codex`, `gh`, and `pi` are now Arch packages). Keep intentionally managed runtimes and tools (such as `go = "latest"` or pinned `node`) in `mise/config.toml`.
4. **Keep one branch (`master`):**
   If a shared file needs a desktop-only or laptop-only tweak, guard it by hostname (`io.popen("uname -n"):read("*l")` in Hyprland Lua, `$(hostname)` in shell scripts) rather than maintaining per-machine git branches.

## Procedure A: Save & Push Local Changes

Run from `/home/gcorreia/Work/personal/configFiles`:

1. **Audit system drift (links, copied skills, packages, and mise tools):**
   ```bash
   ./.agents/skills/dotfiles-sync/scripts/audit-system.sh
   ```
   *(Or run `./import.sh` alone if you only want link/skill status.)*
2. **Reconcile any `[*] Regular file on system` entries before syncing:**
   For each non-symlinked file (typically `~/.config/omarchy/shell.json` or `~/.config/mise/config.toml`), inspect the diff against the repo copy:
   ```bash
   diff -u ~/.config/omarchy/shell.json ./omarchy/shell.json
   diff -u ~/.config/mise/config.toml ./mise/config.toml
   ```
   - If the system file has newer changes you want on both machines (e.g., bar layout edits or a new mise tool), copy it into the repo (or run `./import.sh --sync` when all regular files should win).
   - If the repo copy is the one you want, skip `--sync` for that file so `setup.sh` restores the symlink.
3. **Restore symlinks and reload live services:**
   ```bash
   ./setup.sh
   ```
   (Use `./setup.sh --install-pkgs` if `packages.txt`, `packages-aur.txt`, or `mise/config.toml` changed.)
4. **Verify and commit:**
   ```bash
   ./import.sh
   bash -n setup.sh import.sh
   git status
   git diff
   ```
   Confirm every tracked path reports `[OK] Symlinked` or `[OK] Synced`, then stage, commit, and push.

## Procedure B: Pull & Apply on the Other Machine

Run from `/home/gcorreia/Work/personal/configFiles`:

1. **Check for local drift before pulling:**
   ```bash
   ./import.sh
   ```
   If `shell.json` or `mise/config.toml` shows `[*] Regular file on system`, inspect `diff -u` and decide whether to commit/keep local edits before pulling.
2. **Pull latest changes:**
   ```bash
   git pull --rebase
   ```
3. **Apply symlinks (and packages if manifests changed):**
   ```bash
   ./setup.sh
   # or if packages.txt / packages-aur.txt / mise/config.toml changed:
   ./setup.sh --install-pkgs
   ```
4. **Validate:**
   - Run `./import.sh` and confirm all paths report `[OK] Symlinked` or `[OK] Synced`.
   - If Hyprland files changed, verify `hyprctl configerrors` prints nothing.
