---
description: Validate this repo and rebuild the system
---

Validate the current repo state and rebuild the system directly from `~/nixos-config` (`NH_FLAKE=~/nixos-config`).

## Steps

1. Show me `git status` and `git diff --stat` so I can confirm the working tree is in the state I want to apply.
   Remind me if any newly created `.nix` files are untracked — Nix flakes only see git-tracked files, so new files must be staged with `git add` first.

2. Verify the Nix configuration evaluates cleanly from this repo:
   `nix eval .#nixosConfigurations.thinkpad.config.system.build.toplevel.drvPath`
   (or `nix-instantiate --parse` on changed files if evaluation fails quickly).

3. If `flake.nix` inputs changed, remind me to refresh the lock file first (`nix flake lock`).

4. Hand `rebuild` (`nh os switch`) back to me — it requires `sudo` with a fingerprint or password at an interactive terminal, so print the command and stop without trying to run it.

5. After rebuilding, remind me to review `git diff` (including any `flake.lock` changes), commit on a branch, and open a PR (`main` requires PRs + passing `check` CI + signed commits).

## Notes

- `~/nixos-config` is the single source of truth; `/etc/nixos` is not used.
- If `flake.lock` is missing from this repo, stop and tell me — rebuilding without it means an unpinned build.
