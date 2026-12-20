@AGENTS.md

## Claude Code–Specific Configuration

`.claude/` in this repo is committed and shared:

- `.claude/settings.json` — permission allowlist for read-only commands used when working here, plus denies for credential paths (`~/.ssh`, `~/.1password`, `~/.claude/.credentials.json`, `~/.gnupg`, `~/.aws`)
- `.claude/commands/rebuild.md` — the `/rebuild` flow for validating and handing off `rebuild`
- `.claude/settings.local.json` is gitignored, for personal overrides
