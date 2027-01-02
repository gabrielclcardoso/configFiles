# Dotfiles (`configFiles`) Agent Guidelines

This repository manages shared Omarchy / Arch Linux configuration across desktop and laptop on a single `master` branch using symlinks ([setup.sh](./setup.sh)) and sync checks ([import.sh](./import.sh)).

For the full step-by-step sync runbook, use the **`dotfiles-sync`** skill ([.agents/skills/dotfiles-sync/SKILL.md](./.agents/skills/dotfiles-sync/SKILL.md)).

## Configuration Buckets

1. **Shared, hand-edited configs (symlinked by `setup.sh`):**
   - `hypr/{hyprland,input,bindings}.lua`, `kitty/kitty.conf`, `nvim/`, `git/config`, `environment.d/90-gcr-ssh-agent.conf`, `.bash_aliases`, `.XCompose`, `electron-flags.conf`, `tensaku/config.toml`, `omarchy/shell.toml`, `omarchy/b3-tracker.json`, `omarchy/defaults/agent`, `omarchy/themes/*`, `omarchy/plugins/*`, `gemini/AGENTS.md`.
2. **Global agent skills (copied by `setup.sh`):**
   - `gemini/skills/*` and `.agents/skills/dotfiles-sync` are copied into `~/.gemini/config/skills/` (and `~/.agents/skills/`) rather than symlinked so Antigravity's cross-repo read boundary never blocks global `SKILL.md` files.
3. **App-mutated configs (symlinks broken by atomic writes):**
   - `omarchy/shell.json` (Omarchy shell uses `atomicWrites: true`) and `mise/config.toml` (`mise use -g` / `unuse -g`).
   - Whenever the GUI, `omarchy bar`, or `mise` modifies them on disk, the symlink in `~/.config/` is replaced by a regular file.
   - **NEVER run `./setup.sh` before checking `./import.sh`:** `setup.sh` backs up non-symlinked system files and overwrites them with the repo copy, which can clobber newer bar or tool changes.
4. **Machine-specific / untracked files (do NOT add to this repo):**
   - `~/.config/hypr/monitors.lua`, `~/.config/hypr/looknfeel.lua`, `~/.config/hypr/autostart.lua`, `~/.bash_secrets`, `~/.local/state/omarchy/`.
   - Keep `omarchy update` independent on each machine.
   - `/etc/mise/conf.d/omarchy-tools.toml` no longer declares lazy mise tools (CLI tools like `codex`, `gh`, and `pi` are now installed as Arch packages). Keep intentionally managed runtimes and tools (e.g. `go`, `node`) in `mise/config.toml`.

## Required Sync Rules for Agents

- **Before committing or after editing system configs:**
  1. Run `./.agents/skills/dotfiles-sync/scripts/audit-system.sh` (or `./import.sh`) to see whether any tracked file became a regular file (`[*]`) or if skills/packages drifted.
  2. Diff any regular file against its repo counterpart before deciding whether to pull it into the repo (`./import.sh --sync`) or keep the repo version.
  3. Run `./setup.sh` to restore symlinks, sync global skills, and reload Hyprland / Omarchy shell.
  4. Verify `./import.sh` shows `[OK] Symlinked` / `[OK] Synced` for all entries, then review `git diff` and commit.
- **After `git pull` on another machine:**
  1. Run `./import.sh` first to check for local drift before overwriting anything.
  2. Run `./setup.sh` (or `./setup.sh --install-pkgs` if `packages.txt`, `packages-aur.txt`, or `mise/config.toml` changed).
- **Desktop vs. laptop differences inside shared files:**
  - Keep one branch (`master`). Guard small host-specific differences by hostname (`uname -n` in Lua or `hostname` in bash) instead of creating separate branches.
