# Security Policy & Threat Model

This document describes the threat model, trust boundaries, implemented controls, deliberate trade-offs, and runtime verification checks for this ThinkPad NixOS workstation (`0xr3x/nixos-config`).

## Threat Model & Priorities

This machine is a daily-driver engineering workstation running NixOS + KDE Plasma (Wayland). Security controls are designed to raise the cost of opportunistic and realistic attacks without breaking everyday development, conferencing, or hardware workflows.

### In Scope (What This Config Defends Against)

1. **Untrusted public & campus Wi-Fi**: MitM tampering, plaintext DNS eavesdropping/spoofing, LLMNR/NBNS poisoning, ARP/ICMP redirect manipulation, and passive device tracking via static MAC/IPv6 addresses.
2. **Malicious USB & Thunderbolt peripherals**: BadUSB keystroke injection and PCIe DMA attacks from untrusted docks, chargers, or thumb drives.
3. **Compromised development dependencies & AI coding agents**: Malicious `npm`/`pip`/`Cargo` post-install scripts, accidental destructive system commands, and prompt-injection attempts to exfiltrate credentials or SSH keys.
4. **Physical theft & offline tampering**: Cold/powered-off disk extraction, unencrypted swap/hibernation dumps, persistent clipboard secret leakage, and unattended session access.

### Out of Scope (Pragmatic Boundaries)

- **Targeted nation-state / firmware implants**: Defending against UEFI bootkits, Intel ME exploits, or hardware interdiction is outside the goal of a general-purpose developer laptop.
- **Hard multi-tenant / Qubes-style compartmentalization**: Daily apps (browser, IDE, video conferencing) share a single Wayland user session; isolation focuses on the highest-risk boundaries (untrusted project code, proprietary office suites, and AI agents).

---

## Trust Boundaries & Implemented Controls

| Domain | Implemented Controls | Where Configured |
| :--- | :--- | :--- |
| **Boot & Disk** | LUKS2 full-disk encryption (including the 48 GiB hibernation swap file on the encrypted root); `/tmp` mounted on `tmpfs` in RAM (`nosuid,nodev`) and `/boot` mounted `fmask=0077,dmask=0077,noexec,nosuid,nodev`; `systemd-boot` with `editor = false` and `configurationLimit = 10`; hibernation-safe kernel params (`intel_iommu=on`, `iommu=force`, `iommu.strict=1`, `efi=disable_early_pci_dma`, `slab_nomerge`, `init_on_alloc=1`, `page_alloc.shuffle=1`, `randomize_kstack_offset=on`, `vsyscall=none`, `systemd.ssh_auto=no`); `fwupd` firmware updates & `smartd` NVMe health alerts; core dumps disabled (`systemd.coredump.enable = false`, PAM hard `core = 0`, `kernel.core_pattern` piped to `false`); OS info suppressed in login banners. | [`configuration.nix`](configuration.nix), [`modules/system/power.nix`](modules/system/power.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix), [`modules/system/security.nix`](modules/system/security.nix) |
| **Privilege Escalation & Nix Daemon** | `nix.settings.trusted-users = [ "root" ]` and `nix.settings.allowed-users = [ "@wheel" ]`; `security.sudo-rs` (Rust `sudo` replacement with `execWheelOnly = true`, `wheelNeedsPassword = true`, 2m timestamp / 1m passwd timeout, interactive fingerprint/password auth); locked root password (`!`) and `su` restricted to `wheel`; 1Password CLI (`programs._1password.enable = false`) intentionally disabled so user-level scripts and AI agents cannot reach vaults through the setgid `op` wrapper (desktop app, browser integration, SSH agent, and `op-ssh-sign` remain active); `dialout` and `lpadmin` removed from user groups; `umask 077` enforced at PAM (`login.defs`) and shell init, plus `FAIL_DELAY = 4` on local logins; AppArmor MAC enabled (`security.apparmor.enable = true`); declarative `systemd` sandboxing on `usbguard-dbus`, `smartd`, `usbmuxd`, `cups`, and `restic`, plus unused `ModemManager` disabled; blacklisted legacy/DMA kernel modules (`dccp`, `sctp`, `rds`, `tipc`, `firewire-core`, `firewire-ohci`, obsolete filesystems); `nf_conntrack_helper` disabled; expanded kernel/network sysctls (`yama.ptrace_scope = 1`, `kptr_restrict = 2`, `dmesg_restrict = 1`, `unprivileged_bpf_disabled = 1`, `bpf_jit_harden = 2`, `kexec_load_disabled = 1`, `dev.tty.ldisc_autoload = 0`, `fs.suid_dumpable = 0`, `fs.protected_fifos = 2`, `fs.protected_regular = 2`, `rp_filter = 2`, `log_martians`, `perf_event_paranoid = 2`, `unprivileged_userfaultfd = 0`, `io_uring_disabled = 1`, `memfd_noexec = 1`, `mmap_min_addr = 65536`, `legacy_tiocsti = 0`, `sysrq = 4`); built-in NixOS security `assertions`. | [`configuration.nix`](configuration.nix), [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix), [`modules/system/networking.nix`](modules/system/networking.nix) |
| **Network & Firewall** | `nftables` deny-by-default firewall (`forward` drops by default, `logReversePathDrops`, `logRefusedConnections`, CUPS server not exposed, global LocalSend port `53317` closed by default); `systemd-resolved` with strict `DNSOverTLS = "yes"` (authenticated TLS cert verification against `Quad9` / `OpenDNS` / `Cloudflare`), `Domains = [ "~." ]` to avoid querying untrusted per-link DHCP resolvers, DNSSEC (`allow-downgrade`), and opt-in `captive-portal-dns` helper (no automatic DHCP-triggered downgrade); IP-based anycast NTP bootstrap (`services.timesyncd.servers`) + stage-1 `rtc_cmos` initrd load so clock sync works without DNS after CMOS resets; `net.ipv4.ip_forward` enabled dynamically only while a `shared` Wi-Fi hotspot is active; LLMNR and Avahi mDNS (`UDP 5353` / `nssmdns4`) disabled; Wi-Fi MAC randomization (`random` + scan randomization); IPv6 privacy extensions (`use_tempaddr = 2`); ARP, ICMP redirect, source-routing, SYN cookies, and RFC 1337 sysctls. | [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/networking.nix`](modules/system/networking.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix) |
| **USB & Hardware** | USBGuard enabled with `implicitPolicyTarget = "block"` (local allowlist kept out of git at `/var/lib/usbguard/rules.conf`); Bluetooth powered off on boot (`powerOnBoot = false`); VT-d IOMMU DMA protection (`iommu=force`, `iommu.strict=1`, `efi=disable_early_pci_dma`) and blacklisted FireWire modules; YubiKey `pcscd` smartcard daemon & udev rules; scoped `uaccess` udev rules for USB-serial / ESP32-C3 devices. | [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix), [`configuration.nix`](configuration.nix) |
| **Desktop Apps & Sandboxing** | Rootless Podman (`docker`-compat user socket via `DOCKER_HOST` in [`modules/home/shell.nix`](modules/home/shell.nix), dedicated `subuid`/`subgid` ranges, user excluded from rootful `podman`/`docker` groups); two-layer Bubblewrap AI agent sandboxing (`agent-sandbox` / `claude-sandbox` in [`modules/home/sandbox.nix`](modules/home/sandbox.nix) with ephemeral `$HOME`, read-only `.git/hooks` & `.git/config`, `--clearenv`, `--unsetenv SSH_AUTH_SOCK`, optional `--offline`, plus `pkgs.socat` + `pkgs.bubblewrap` for Claude Code's native `/sandbox`); Bubblewrap-sandboxed Flatpaks (`nix-flatpak` pinned to reviewed upstream `main` with `writeMode = "replace"`, `pruneUnmanagedOverrides = true`, `uninstallUnused = true`, and exponential restart backoff; WPS Office locked down with `!network`, `!host`, `!home`, scoped to `~/Documents/wps`, plus tightened filesystem sandboxes for Zoom, Teams `teams_for_linux`, Nuclear, and Surfshark); KDE Klipper hardened against clipboard history persistence (`MaxClipItems = 1`, `KeepClipboardContents = false`); Kitty `copy_on_select = "no"` and blocked OSC 52 clipboard reads (`clipboard_control`); bash `historyIgnore` + Atuin `secrets_filter` / `history_filter`. | [`modules/system/virtualisation.nix`](modules/system/virtualisation.nix), [`modules/home/sandbox.nix`](modules/home/sandbox.nix), [`modules/home/flatpak.nix`](modules/home/flatpak.nix), [`modules/home/security.nix`](modules/home/security.nix), [`modules/home/terminal.nix`](modules/home/terminal.nix), [`modules/home/shell.nix`](modules/home/shell.nix) |
| **AI Agent Governance** | Human-in-the-loop declarative workflow: agents never get `sudo` and hand rebuilds back to the user after `nix flake check --no-build`. [`.claude/settings.json`](.claude/settings.json) enforces a narrowed read-only allowlist (`nix flake check --no-build`, no unrestricted `journalctl`) and denies 30 sensitive credential/secret paths (including `/var/lib/agenix/**` and `~/.config/agenix/**`) mirrored across `Read`, `Grep`, and `Glob`. GitHub branch ruleset on `main` requires PRs, passing SHA-pinned CI checks (`nix flake check --no-build`, `statix`, `deadnix`, `shellcheck`, `zizmor`, and `gitleaks` — all pinned via `--inputs-from .`), and 1Password-signed commits (`op-ssh-sign`). Repo-scoped `.githooks/pre-commit` and `.githooks/pre-push` run `gitleaks` against [`.gitleaks.toml`](.gitleaks.toml) before commits/pushes leave the machine, [`.github/copilot-instructions.md`](.github/copilot-instructions.md) guides Copilot reviews toward leak detection and hardening regressions, `fetch.prune` and `transfer/receive.fsckObjects` are enabled, and [`.github/workflows/weekly-update.yml`](.github/workflows/weekly-update.yml) opens rolling pre-verified update PRs. | [`AGENTS.md`](AGENTS.md), [`.claude/settings.json`](.claude/settings.json), [`.github/workflows/check.yml`](.github/workflows/check.yml), [`.github/workflows/weekly-update.yml`](.github/workflows/weekly-update.yml), [`.github/dependabot.yml`](.github/dependabot.yml), [`.github/copilot-instructions.md`](.github/copilot-instructions.md), [`.gitleaks.toml`](.gitleaks.toml), [`modules/home/git.nix`](modules/home/git.nix) |
| **Secrets & Backups** | No private keys or plaintext secrets in git or the world-readable `/nix/store`. Declarative host secrets (user login hash + restic password) are encrypted with post-quantum hybrid `age` (`ML-KEM-768 + X25519`) via `agenix` (`secrets/*.age`), decrypted at boot into root-only RAM (`/run/agenix`) using `/var/lib/agenix/host.key`, enabling `users.mutableUsers = false`. SSH keys stay in 1Password (`IdentityAgent ~/.1password/agent.sock`, `ForwardAgent no`, `HashKnownHosts yes`); the setgid `op` CLI is disabled (`programs._1password.enable = false`). Nightly encrypted, deduplicated `restic` backups use root-only `services.restic.backups.thinkpad.repositoryFile` (`/var/lib/secrets/restic-thinkpad-repo`, supporting authenticated SFTP with pinned host keys or `rest-server --append-only` over VPN) and `agenix`-managed `restic-password`, with systemd service hardening (`NoNewPrivileges`, `PrivateTmp`, `ProtectKernel*`, `ConditionPathExists`) and `7d/5w/12m` pruning. Vendor binary downloads (`packages/sources.json`) are checksum-verified via [`bump-versions.sh`](bump-versions.sh). | [`modules/system/secrets.nix`](modules/system/secrets.nix), [`secrets/secrets.nix`](secrets/secrets.nix), [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/backup.nix`](modules/system/backup.nix), [`modules/home/git.nix`](modules/home/git.nix), [`packages/sources.json`](packages/sources.json), [`bump-versions.sh`](bump-versions.sh) |

---

## Deliberate Trade-offs

Hardening always involves trade-offs. The following choices are intentional and documented so they are not mistaken for oversights:

- **`nixpkgs.config.allowUnfree = true`**: Required for daily-driver proprietary software and firmware (1Password, VS Code, Claude Code/Desktop, dbt Fusion, RStudio, Obsidian, Zoom). Risk is reduced by keeping high-risk proprietary apps sandboxed (e.g., WPS Office Flatpak with `!network`, tightened Flatpak sandboxes for Zoom/Teams/Nuclear/Surfshark), verifying vendor binary hashes in [`packages/sources.json`](packages/sources.json) via [`bump-versions.sh`](bump-versions.sh), and pinning `nix-flatpak` to a reviewed upstream commit.
- **LUKS `allowDiscards = true` (and `bypassWorkqueues = true`)**: Enables periodic SSD TRIM (`services.fstrim`) and avoids dm-crypt workqueue overhead on the DRAM-less NVMe drive. Enabling TRIM leaks block-level free-space metadata (approximate disk usage and filesystem layout) to an attacker with physical disk access, though encryption keys and plaintext data remain protected. For a laptop workstation, NVMe longevity and I/O responsiveness outweigh concealing free-space distribution.
- **`security.protectKernelImage` left disabled**: Enabling `protectKernelImage = true` blocks kernel hibernation image loading and breaks `suspend-then-hibernate`. Keeping hibernation working (writing RAM to the LUKS-encrypted 48 GiB swap file after 30 minutes of suspend) prevents battery drain and ensures RAM contents are encrypted at rest when powered down. `kernel.kexec_load_disabled = 1` remains enabled to block live kernel replacement.
- **Unprivileged user namespaces kept enabled**: Disabling `kernel.unprivileged_userns_clone` shrinks local kernel privilege-escalation surface, but breaks rootless Podman containers and Bubblewrap/Flatpak sandboxes. On a single-user workstation, isolating untrusted dev dependencies and proprietary desktop applications provides a larger net security benefit than disabling user namespaces.
- **Brave runs under XWayland (`--ozone-platform=x11`)**: Native Wayland currently aborts under Vulkan (`--ozone-platform=wayland is not compatible with Vulkan`). XWayland lacks inter-client display isolation compared to native Wayland, so primary/authenticated browsing and secret entry stay in native Wayland apps (Zen Browser, 1Password) until the upstream Vulkan + Wayland issue is resolved.

---

## Runtime Verification Checks

Run these commands after a rebuild (`rebuild` / `nh os switch`) to verify that key controls are active at runtime:

```bash
# 1. Nix daemon least-privilege policy (trusted-users = root; allowed-users = @wheel)
nix config show trusted-users
nix config show allowed-users

# 2. Strict encrypted DNS (DNSOverTLS=yes), DNSSEC mode, and LLMNR disabled
resolvectl status

# 3. Active nftables firewall ruleset (deny-by-default input/forward chains)
sudo nft list ruleset

# 4. Bootloader status, active generation, editor=false, and UEFI/Secure Boot state
bootctl status

# 5. Confirm all system units (usbguard, resolved, restic timers, etc.) are healthy
systemctl --failed
```

Additional spot checks for kernel, container, and USB isolation:

```bash
# Kernel hardening sysctls
sysctl kernel.yama.ptrace_scope kernel.kptr_restrict kernel.dmesg_restrict \
       kernel.unprivileged_bpf_disabled kernel.kexec_load_disabled

# Confirm rootless Podman
podman info --format '{{.Host.Security.Rootless}}'

# Inspect allowed/blocked USB devices
sudo usbguard list-devices
```

---

## Security Roadmap

Planned future hardening upgrades:

1. **Hardware-Backed Authentication (YubiKey `pam_u2f` + FIDO2 LUKS)**: Build on existing YubiKey/PIV support to add FIDO2 LUKS (`--fido2-with-user-pin=yes`) and required `pam_u2f` 2FA once a backup security key is enrolled.
2. **NixPak App Sandboxing**: Wrap host-installed non-Flatpak desktop applications (`claude-desktop`, `rstudio`, `telegram-desktop`, `transmission_4-gtk`, `mpv`) in declarative Bubblewrap sandboxes with minimal filesystem and XDG portal access.
3. **Outbound Application Firewall (`OpenSnitch`)**: Add per-process outbound egress visibility and policy enforcement once tuned against daily dev/Electron workflows.
4. **Authenticated Time (`chrony` + NTS)**: Replace plain NTP (`systemd-timesyncd`) with TLS-authenticated Network Time Security once the hardware CMOS battery is replaced.
5. **UEFI Secure Boot via Lanzaboote**: Sign kernels and initrds with locally managed Secure Boot keys for evil-maid protection (deferred while `suspend-then-hibernate` is prioritized over kernel `lockdown=integrity`).

---

## Reporting Issues

This repository is a personal workstation configuration shared as a public reference. If you spot a security misconfiguration, leaked identifier, or hardening improvement:

- For general hardening suggestions or non-sensitive misconfigurations, open an issue or pull request.
- **Never post secrets, tokens, private keys, or sensitive host details in public issues or pull requests.** If you discover an accidental secret exposure in the repository history, please contact the maintainer privately via GitHub security advisories (if enabled) or direct profile contact rather than posting details publicly.
