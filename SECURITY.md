# Security Policy & Threat Model

This document describes the threat model, trust boundaries, implemented controls, deliberate trade-offs, and runtime verification checks for this NixOS workstation (`0xr3x/nixos-config`).

## Threat Model & Priorities

This machine is a daily-driver engineering workstation running NixOS and KDE Plasma on Wayland. Controls are chosen to raise the cost of opportunistic and realistic attacks without breaking development, conferencing, or hardware workflows.

### In Scope

1. Untrusted public and campus Wi-Fi: MitM tampering, plaintext DNS eavesdropping or spoofing, LLMNR/mDNS poisoning, ARP/ICMP redirect manipulation, and passive device tracking via static MAC or IPv6 addresses.
2. Malicious USB and Thunderbolt peripherals: BadUSB keystroke injection and PCIe DMA attacks from untrusted docks, chargers, or drives.
3. Compromised development dependencies and AI coding agents: malicious `npm`/`pip`/`Cargo` post-install scripts, accidental destructive commands, and prompt-injection attempts to exfiltrate credentials or SSH keys.
4. Physical theft and offline tampering: powered-off disk extraction, unencrypted swap or hibernation dumps, persistent clipboard secret leakage, and unattended session access.

### Out of Scope

- Targeted nation-state or firmware implants: defending against UEFI bootkits, Intel ME exploits, or physical hardware interdiction is outside the goal of a general-purpose workstation.
- Qubes-style multi-tenant compartmentalization: daily apps (browser, IDE, video calls) share a single Wayland user session; isolation focuses on the highest-risk boundaries (untrusted project code, proprietary office apps, and AI agents).

## Trust Boundaries & Implemented Controls

| Domain | Implemented Controls | Where Configured |
| :--- | :--- | :--- |
| Boot & Disk | LUKS2 full-disk encryption (including the hibernation swap file on the encrypted root); `/tmp` mounted on `tmpfs` (`nosuid,nodev`) and `/boot` mounted `fmask=0077,dmask=0077,noexec,nosuid,nodev`; `systemd-boot` with `editor = false` and `configurationLimit = 10`; hibernation-safe kernel params (`intel_iommu=on`, `iommu=force`, `iommu.strict=1`, `efi=disable_early_pci_dma`, `slab_nomerge`, `init_on_alloc=1`, `page_alloc.shuffle=1`, `randomize_kstack_offset=on`, `vsyscall=none`, `systemd.ssh_auto=no`); `fwupd` firmware updates and `smartd` NVMe alerts; core dumps disabled (`systemd.coredump.enable = false`, PAM hard `core = 0`, `kernel.core_pattern` piped to `false`); OS info stripped from login banners. | [`configuration.nix`](configuration.nix), [`modules/system/power.nix`](modules/system/power.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix), [`modules/system/security.nix`](modules/system/security.nix) |
| Privilege Escalation & Host Daemons | `nix.settings.trusted-users = [ "root" ]` and `nix.settings.allowed-users = [ "@wheel" ]`; `security.sudo-rs` (`execWheelOnly = true`, `wheelNeedsPassword = true`, 2m timestamp / 1m passwd timeout, interactive fingerprint or password auth); locked root password (`!`) and `su` restricted to `wheel`; 1Password CLI (`programs._1password.enable = false`) disabled so user scripts and AI agents cannot reach vaults through the setgid `op` wrapper (desktop app, browser integration, SSH agent, and `op-ssh-sign` remain active); `dialout` and `lpadmin` dropped from user groups; `umask 077` at PAM (`login.defs`) and shell init plus `FAIL_DELAY = 4` on local logins; AppArmor MAC (`security.apparmor.enable = true`, `killUnconfinedConfinables = false`); declarative `systemd` sandboxing on `usbguard-dbus`, `smartd`, `usbmuxd`, `cups`, and `restic`, with unused `ModemManager` disabled; blacklisted legacy/DMA kernel modules (`dccp`, `sctp`, `rds`, `tipc`, `firewire-core`, `firewire-ohci`, obsolete filesystems); `nf_conntrack_helper` disabled; kernel/network sysctls (`yama.ptrace_scope = 1`, `kptr_restrict = 2`, `dmesg_restrict = 1`, `unprivileged_bpf_disabled = 1`, `bpf_jit_harden = 2`, `kexec_load_disabled = 1`, `dev.tty.ldisc_autoload = 0`, `fs.suid_dumpable = 0`, `fs.protected_fifos = 2`, `fs.protected_regular = 2`, `rp_filter = 2`, `log_martians`, `perf_event_paranoid = 2`, `unprivileged_userfaultfd = 0`, `io_uring_disabled = 1`, `memfd_noexec = 1`, `mmap_min_addr = 65536`, `legacy_tiocsti = 0`, `sysrq = 4`); built-in NixOS security `assertions`. | [`configuration.nix`](configuration.nix), [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix), [`modules/system/networking.nix`](modules/system/networking.nix) |
| Network & Firewall | `nftables` deny-by-default firewall (`forward` drops by default, `logReversePathDrops`, `logRefusedConnections`, CUPS not exposed, global LocalSend port `53317` closed); `systemd-resolved` with strict `DNSOverTLS = "yes"` (authenticated TLS cert verification against Quad9, OpenDNS, and Cloudflare), `Domains = [ "~." ]` so untrusted per-link DHCP resolvers are not queried, DNSSEC (`allow-downgrade`), and an opt-in `captive-portal-dns` helper (no automatic DHCP downgrade); IP-based anycast NTP bootstrap (`services.timesyncd.servers`) and stage-1 `rtc_cmos` initrd loading so clock sync works without DNS if the RTC resets; `net.ipv4.ip_forward` enabled dynamically only while a `shared` Wi-Fi hotspot is active; LLMNR and Avahi mDNS (`UDP 5353` / `nssmdns4`) disabled; Wi-Fi MAC randomization (`random` + scan randomization); IPv6 privacy extensions (`use_tempaddr = 2`); ARP, ICMP redirect, source-routing, SYN cookies, and RFC 1337 sysctls. | [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/networking.nix`](modules/system/networking.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix) |
| USB & Hardware | USBGuard enabled with `implicitPolicyTarget = "block"` (local allowlist kept out of git at `/var/lib/usbguard/rules.conf`); Bluetooth powered off on boot (`powerOnBoot = false`); VT-d IOMMU DMA protection (`iommu=force`, `iommu.strict=1`, `efi=disable_early_pci_dma`) and blacklisted FireWire modules; YubiKey `pcscd` smartcard daemon and udev rules; scoped `uaccess` udev rules for USB-serial / ESP32-C3 devices. | [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/hardware.nix`](modules/system/hardware.nix), [`configuration.nix`](configuration.nix) |
| Desktop Apps & Sandboxing | Rootless Podman (`docker`-compat user socket via `DOCKER_HOST` in [`modules/home/shell.nix`](modules/home/shell.nix), dedicated `subuid`/`subgid` ranges, user excluded from rootful `podman`/`docker` groups); two-layer Bubblewrap AI agent sandboxing (`agent-sandbox` / `claude-sandbox` in [`modules/home/sandbox.nix`](modules/home/sandbox.nix) with ephemeral `$HOME`, read-only `.git/hooks` and `.git/config`, `--clearenv`, `--unsetenv SSH_AUTH_SOCK`, optional `--offline`, plus `pkgs.socat` and `pkgs.bubblewrap` for Claude Code `/sandbox`); Bubblewrap-sandboxed Flatpaks (`nix-flatpak` pinned to reviewed upstream `main` with `writeMode = "replace"`, `pruneUnmanagedOverrides = true`, `uninstallUnused = true`, and exponential restart backoff; WPS Office locked down with `!network`, `!host`, `!home`, scoped to `~/Documents/wps`, plus tightened sandboxes for Zoom, Teams `teams_for_linux`, Nuclear, and Surfshark); KDE Klipper clipboard history disabled (`MaxClipItems = 1`, `KeepClipboardContents = false`); Kitty `copy_on_select = "no"` and blocked OSC 52 clipboard reads (`clipboard_control`); bash `historyIgnore` and Atuin `secrets_filter` / `history_filter`. | [`modules/system/virtualisation.nix`](modules/system/virtualisation.nix), [`modules/home/sandbox.nix`](modules/home/sandbox.nix), [`modules/home/flatpak.nix`](modules/home/flatpak.nix), [`modules/home/security.nix`](modules/home/security.nix), [`modules/home/terminal.nix`](modules/home/terminal.nix), [`modules/home/shell.nix`](modules/home/shell.nix) |
| AI Agent Governance | Human-in-the-loop workflow: agents never get `sudo` and hand rebuilds back to the user after `nix flake check --no-build`. [`.claude/settings.json`](.claude/settings.json) enforces a narrowed read-only allowlist (`nix flake check --no-build`, no unrestricted `journalctl`) and denies 30 sensitive paths (including `/var/lib/agenix/**` and `~/.config/agenix/**`) across `Read`, `Grep`, and `Glob`. GitHub branch ruleset on `main` requires PRs, passing SHA-pinned CI checks (`nix flake check --no-build`, `statix`, `deadnix`, `shellcheck`, `zizmor`, and `gitleaks`, all pinned via `--inputs-from .`), and 1Password-signed commits (`op-ssh-sign`). Repo-scoped `.githooks/pre-commit` and `.githooks/pre-push` validate `age-encryption.org/v1` ciphertext headers on `secrets/*.age` and run `gitleaks` against [`.gitleaks.toml`](.gitleaks.toml); [`.github/copilot-instructions.md`](.github/copilot-instructions.md) prioritizes leak detection and hardening regressions; `fetch.prune` and `transfer/receive.fsckObjects` are enabled; [`.github/workflows/weekly-update.yml`](.github/workflows/weekly-update.yml) opens rolling pre-verified update PRs. | [`AGENTS.md`](AGENTS.md), [`.claude/settings.json`](.claude/settings.json), [`.github/workflows/check.yml`](.github/workflows/check.yml), [`.github/workflows/weekly-update.yml`](.github/workflows/weekly-update.yml), [`.github/dependabot.yml`](.github/dependabot.yml), [`.github/copilot-instructions.md`](.github/copilot-instructions.md), [`.gitleaks.toml`](.gitleaks.toml), [`modules/home/git.nix`](modules/home/git.nix) |
| Secrets & Backups | No private keys or plaintext secrets in git or `/nix/store`. Host secrets (user login hash and restic password) are encrypted with post-quantum hybrid `age` (`ML-KEM-768 + X25519`) via `agenix` (`secrets/*.age`) and decrypted at boot into root-only RAM (`/run/agenix`) using `/var/lib/agenix/host.key`, enabling `users.mutableUsers = false`. SSH keys stay in 1Password (`IdentityAgent ~/.1password/agent.sock`, `ForwardAgent no`, `HashKnownHosts yes`) with the setgid `op` CLI disabled. Nightly encrypted `restic` backups use root-only `repositoryFile` (`/var/lib/secrets/restic-workstation-repo`, supporting authenticated SFTP with pinned host keys or `rest-server --append-only` over VPN) and `agenix`-managed `restic-password`, with systemd sandboxing (`NoNewPrivileges`, `PrivateTmp`, `ProtectKernel*`, `ConditionPathExists`) and `7d/5w/12m` pruning. Vendor binary downloads (`packages/sources.json`) are checksum-verified via [`bump-versions.sh`](bump-versions.sh). | [`modules/system/secrets.nix`](modules/system/secrets.nix), [`secrets/secrets.nix`](secrets/secrets.nix), [`modules/system/security.nix`](modules/system/security.nix), [`modules/system/backup.nix`](modules/system/backup.nix), [`modules/home/git.nix`](modules/home/git.nix), [`packages/sources.json`](packages/sources.json), [`bump-versions.sh`](bump-versions.sh) |

## Deliberate Trade-offs

These choices are intentional:

- `nixpkgs.config.allowUnfree = true`: required for daily-driver proprietary software and firmware (1Password, VS Code, Claude Code/Desktop, dbt Fusion, RStudio, Obsidian, Zoom). High-risk proprietary apps stay sandboxed (WPS Office Flatpak with `!network`, tightened Flatpak overrides for Zoom/Teams/Nuclear/Surfshark), vendor binary hashes in [`packages/sources.json`](packages/sources.json) are verified via [`bump-versions.sh`](bump-versions.sh), and `nix-flatpak` is pinned to a reviewed commit.
- LUKS `allowDiscards = true` and `bypassWorkqueues = true`: enables periodic SSD TRIM (`services.fstrim`) and avoids dm-crypt workqueue overhead on a DRAM-less NVMe drive. TRIM leaks approximate free-space distribution on offline disk inspection (keys and plaintext remain protected), which is an accepted trade-off for NVMe longevity and responsiveness.
- `security.protectKernelImage` left disabled: enabling it blocks kernel hibernation image loading and breaks `suspend-then-hibernate`. Keeping hibernation working (writing RAM to the LUKS-encrypted swap file after 30 minutes of suspend) avoids battery drain and keeps RAM encrypted at rest when powered down. `kernel.kexec_load_disabled = 1` still blocks live kernel replacement.
- Unprivileged user namespaces kept enabled: disabling `kernel.unprivileged_userns_clone` shrinks local kernel privilege-escalation surface, but breaks rootless Podman and Bubblewrap/Flatpak sandboxes. On a single-user workstation, isolating untrusted dev dependencies and desktop apps provides a larger net security benefit.
- Brave runs under XWayland (`--ozone-platform=x11`): native Wayland currently aborts under Vulkan (`--ozone-platform=wayland is not compatible with Vulkan`). Because XWayland lacks inter-client display isolation, primary authenticated browsing and secret entry stay in native Wayland apps (Zen Browser, 1Password) until the upstream Vulkan/Wayland issue is resolved.

## Runtime Verification Checks

Run these commands after a `rebuild` (and reboot for kernel/mount changes) to verify controls at runtime:

```bash
# 1. Nix daemon policy (trusted-users = root; allowed-users = @wheel)
nix config show trusted-users
nix config show allowed-users

# 2. Strict encrypted DNS (DNSOverTLS=yes, Domains=~.), DNSSEC, and IP-NTP sync
resolvectl status
resolvectl query example.com
timedatectl timesync-status

# 3. Active nftables firewall ruleset (deny-by-default input/forward chains)
sudo nft list ruleset

# 4. Bootloader status (editor=false), hardened /boot and /tmp mounts, AppArmor
bootctl status
mount | grep -E ' /boot | /tmp '
sudo aa-status

# 5. Decrypted agenix secrets, daemon sandboxing scores, and failed units
sudo ls -la /run/agenix/
systemd-analyze security usbguard-dbus smartd usbmuxd cups
systemctl --failed
```

Additional spot checks for kernel sysctls, rootless containers, and USBGuard:

```bash
sysctl kernel.yama.ptrace_scope kernel.kptr_restrict kernel.dmesg_restrict \
       kernel.unprivileged_bpf_disabled kernel.kexec_load_disabled \
       kernel.io_uring_disabled vm.mmap_min_addr

podman info --format '{{.Host.Security.Rootless}}'
sudo usbguard list-devices
```

## Security Roadmap

1. Hardware-backed authentication (YubiKey `pam_u2f` + FIDO2 LUKS): add FIDO2 LUKS (`--fido2-with-user-pin=yes`) and required `pam_u2f` 2FA once a backup security key is enrolled.
2. NixPak app sandboxing: wrap host-installed non-Flatpak desktop apps (`claude-desktop`, `rstudio`, `telegram-desktop`, `transmission_4-gtk`, `mpv`) in declarative Bubblewrap sandboxes with minimal filesystem and XDG portal access.
3. Outbound application firewall (`OpenSnitch`): add per-process outbound egress visibility and policy enforcement once tuned against daily dev and Electron workflows.
4. Authenticated time (`chrony` + NTS): replace plain NTP (`systemd-timesyncd`) with TLS-authenticated Network Time Security once backed by a reliable hardware RTC.
5. UEFI Secure Boot via Lanzaboote: sign kernels and initrds with locally managed Secure Boot keys for evil-maid protection (deferred while `suspend-then-hibernate` is prioritized over kernel `lockdown=integrity`).

## Reporting Issues

This repository is a personal workstation configuration shared as a public reference. For general hardening suggestions or non-sensitive misconfigurations, open an issue or pull request.

Do not post secrets, tokens, private keys, or sensitive host details in public issues or pull requests. If you spot an accidental secret exposure in the repository, contact the maintainer privately rather than posting details publicly.
