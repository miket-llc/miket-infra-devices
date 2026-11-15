# Armitage — Performance Cleanup / Debloat Baseline

**Date:** 2026-11-09 (written up 2026-11-14)
**Device:** armitage (Alienware m16 R2, Windows 11 Pro, Core Ultra 7 155H, RTX 4070 Laptop, 32 GB)
**Trigger:** Back on Windows since 2026-11-02; strip OEM/consumer cruft and tune for gaming.
**Status:** ✅ Applied by a one-off script on 2026-11-09, except the Defender exclusions (see below)
**Repeatable form:** `windows_optimize` Ansible role, settings in `ansible/host_vars/armitage.yml`
(`make deploy-windows-optimize HOST=armitage`; re-run after feature updates). The original
`Optimize-Armitage.ps1` was never committed and was retired on 2026-11-14.

## What the role enforces on armitage

Shared baseline (role defaults, same on wintermute): Store bloat removed and deprovisioned,
DiagTrack + dmwappushservice disabled, telemetry at Required, consumer features / tips / ads /
silent app installs off, Edge startup boost + background mode off, CEIP / compatibility-appraiser
/ SoftLanding scheduled tasks disabled, Fast Startup off, stale temp files (> 7 days) trimmed.

armitage only (`host_vars/armitage.yml`):

| Area | Setting | Why |
|---|---|---|
| Store apps | Solitaire, Start Experiences, new Outlook, personal Teams (`MSTeams`), Copilot, Dell SupportAssist | Unused |
| Startup | Steam, Epic, Edge auto-launch switched off (still installed); Phone Link, Cross Device, Killer Control Center, Intel Graphics Software startup tasks off | Faster logon; launch on demand |
| Services | `Killer Analytics Service`, `dptftcs` (Intel DTT telemetry) disabled | Telemetry, no function lost |
| Gaming | Background recording off (Game Bar still usable), Game Mode on, HAGS on (`HwSchMode=2`, needed for DLSS Frame Generation), flip-model + VRR for windowed games | FPS / latency |
| Security | **Memory Integrity (HVCI) off** | ~5-10 % FPS back at the cost of kernel code-integrity protection. Owner's call, 2026-11-09 |
| Security | **Defender real-time exclusions**: `C:\Users\mdt\dev`, Steam `steamapps`, `Epic Games` | Build and game-load I/O. Owner's call, 2026-11-09 |
| Power | PCIe ASPM off on AC; DC stays Balanced | dGPU/NVMe wake latency; battery life unchanged |

**Kept on purpose:** NoMachine, Tailscale, sshd/WinRM, windows_exporter, OneDrive,
NVIDIA/Intel/Realtek/Dolby drivers and panels, Razer, Phone Link (startup off only),
Steam/Epic (startup off only). Widgets is off via Settings: the policy key and `TaskbarDa`
are ACL-locked (UCPD) on 24H2+, so neither the script nor the role touches them.

## One-off work (not in the role)

Win32 uninstalls, verified gone on 2026-11-14 unless noted:

| Program | Result |
|---|---|
| Okta Verify | gone |
| Dell SupportAssist PC Analytics, Dell CSD SubAgent (MSI + InstallShield), Dell Core Services | gone |
| Dell Connected Service Delivery | **still installed** as "Dell Connected Service Delivery SubAgent"; uninstall by hand from Settings → Apps if wanted |
| PlayStation Accessories | gone |
| Heroic Games Launcher | gone |
| Copilot (Edge-based win32 app) | gone |

Also run once: pending Windows Update **driver** updates installed, and a system restore point
("Before Optimize-Armitage") taken first.

## Follow-ups

- **Defender exclusions are not in place.** On 2026-11-14 `Get-MpPreference` (elevated) showed
  no exclusion paths, so the 2026-11-09 `Add-MpPreference` calls either failed or were reverted
  (Tamper Protection is on). The next role run will add them; drop
  `windows_optimize_defender_exclusions` from host_vars first if they are no longer wanted.
- Four suggestion settings that only wintermute's script had are new for armitage on the first
  role run: `RotatingLockScreenOverlayEnabled`, `PreInstalledAppsEnabled`,
  `OemPreInstalledAppsEnabled`, `ScoobeSystemSettingEnabled` (the "finish setting up your
  device" nag).

## Verification

```powershell
Get-Service DiagTrack, dmwappushservice, 'Killer Analytics Service', dptftcs -EA 0 | Select Name, StartType   # Disabled
(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity').Enabled   # 0
(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers').HwSchMode                                       # 2
(Get-MpPreference).ExclusionPath                                                                                             # the three paths (elevated)
```

From akira: `make deploy-windows-optimize-check HOST=armitage` should report no changes once applied.
