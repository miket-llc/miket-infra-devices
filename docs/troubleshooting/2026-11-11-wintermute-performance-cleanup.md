# Wintermute — Performance Cleanup / Debloat Baseline

**Date:** 2026-11-11
**Device:** wintermute (Windows 11 Pro 26300, i9-10900K, RTX 4070 Super, 64 GB)
**Trigger:** Same exercise as armitage (strip what the box no longer needs, fix regressions, document the baseline).
**Status:** ✅ Applied — reboot pending for the Hyper-V/Containers feature removal
**Repeatable form:** `windows_optimize` Ansible role, settings in `ansible/host_vars/wintermute.yml` (`make deploy-windows-optimize HOST=wintermute`; re-run after feature updates). Replaced `Optimize-Wintermute.ps1` on 2026-11-14.

## Executive Summary

wintermute had drifted from the October 2026 "no container runtime, no local LLM" decision and
carried a year of accumulated desktop cruft:

- **Docker Desktop was back** (4.65.0, install dir dated 2026-03-20) despite the 2025-12-03 ban,
  sitting in HKCU Run, and it had dragged in the full **Hyper-V + Containers** feature set
  (`vmms`/`vmcompute` running). Only `VirtualMachinePlatform` is needed for WSL2.
- The retired vLLM **"Wintermute Auto Mode Switcher"** scheduled task was still firing at boot,
  logon and daily, and failing (`LastTaskResult = 1`).
- A **25.6 GB `hiberfil.sys`** existed even though the sleep runbook sets hibernate timeout to
  never and Fast Startup is off.
- **Startup**: Edge auto-launch, Epic launcher, Opera assistant, OneNote send-to, Adobe CC +
  CCXProcess, Docker Desktop.
- **~20 always-on vendor services** (Razer Chroma ×3 + Game Manager, Nahimic, Interhaptics,
  Red Giant, Dell TechHub + Client Management, Chrome Remote Desktop, DiagTrack …).
- **Duplicate installs**: Cinema 4D 2024 next to 2025, .NET SDK 8.0.301 next to 8.0.416,
  Media Encoder 2024 next to 2025 (kept by owner decision).
- **Redundant remote access**: Chrome Remote Desktop host service + TigerVNC alongside the
  fleet-standard NoMachine.
- **Caches**: 28 GB NVIDIA DXCache, 5.4 GB Codex pip cache, 3.5 GB NVIDIA app driver download
  cache, 7 GB of byte-identical `(1)`/`(2)` duplicate downloads, no `.wslconfig` (WSL2 free to
  balloon to 32 GB).
- **23 Store apps** nobody uses (Bing*, Skype, Mixed Reality Portal, Clipchamp, Prime Video,
  Apple TV, Dev Home, Power Automate, personal Teams, Phone Link, …).

## Baseline before

| Metric | Value |
|---|---|
| C: used / free | 1463.9 GB / 397.5 GB |
| RAM | 64 GB, 16.8 GB free with a game + 3 IDEs open |
| Power plan | Balanced (left as-is, see Notes) |
| Running third-party/auto services | 48 |
| HKCU/HKLM Run entries | 11 + 3 startup-folder links |
| Hyper-V-All / Containers | Enabled (from Docker Desktop) |
| hiberfil.sys | 25.56 GB |

## How to diagnose (what was run)

```powershell
# Startup surface
Get-CimInstance Win32_StartupCommand | Select Name, Command, Location
# Services that aren't core Windows and are running or auto
Get-CimInstance Win32_Service | ? { $_.State -eq 'Running' -or $_.StartMode -eq 'Auto' } | ? PathName -notmatch svchost
# Installed Win32 apps with size + date (both hives + HKCU)
Get-ItemProperty HKLM:\Software\*\Microsoft\Windows\CurrentVersion\Uninstall\*, HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* | ? DisplayName | Select DisplayName, EstimatedSize, InstallDate
# Store apps
Get-AppxPackage | ? { -not $_.IsFramework } | Select Name
# Feature state without elevation
Get-CimInstance Win32_OptionalFeature | ? Name -match 'Hyper|Subsystem-Linux|VirtualMachinePlatform|Containers'
# Non-Microsoft scheduled tasks and their last result
Get-ScheduledTask | ? { $_.TaskPath -notmatch '^\\Microsoft\\' } | % { Get-ScheduledTaskInfo $_.TaskName }
# Where the disk went
Get-ChildItem C:\, $env:LOCALAPPDATA -Directory | % { "{0,8:N1} GB {1}" -f ((gci $_.FullName -Recurse -File -Force -EA 0 | measure Length -Sum).Sum/1GB), $_.Name }
```

## What was removed

### Win32 programs (one-off, by owner decision)

| Program | Why | Size |
|---|---|---|
| Docker Desktop 4.65.0 | Banned 2025-12-03; reinstalled 2026-03; no container runtime on this host | 4.1 GB |
| Chrome Remote Desktop Host | `chromoting` service always on; NoMachine + Tailscale is the standard | 51 MB |
| TigerVNC 1.15 | Redundant with NoMachine | 24 MB |
| Opera Stable + Browser Assistant + 2 autoupdate tasks | Unused third browser | ~150 MB |
| Maxon Cinema 4D 2024 | Superseded by 2025 (kept) | 2.8 GB |
| Microsoft .NET SDK 8.0.301 | Superseded by 8.0.416 (kept) | 950 MB |
| Copilot (Edge-based win32 app) | Unused (`copilot_setup.exe --uninstall` exited 19, but the install dir and Add/Remove entry are gone) | — |

**Kept on purpose:** Adobe Media Encoder 2024 (owner), Windows SDK 10.0.19041 (VS Build Tools
2022 may depend on it), Netdata + windows_exporter (fleet observability), Alienware Command
Center + Dell services (fan control — demoted to Manual, not removed), Razer Synapse (Basilisk V3
+ Nommo Chroma present), Logi Options+ (BRIO), all HOTAS tooling under `C:\tools`.

### Store apps (removed for all users + deprovisioned)

Bing News / Search / Weather, Get Help, Feedback Hub, Dev Home, Power Automate, Maps, People,
Office Hub, M365 Companions, Edge Game Assist, Clipchamp, Prime Video, Apple TV, Sound Recorder,
Alarms, Sticky Notes, To Do, personal Teams (`MicrosoftTeams`), Phone Link, Skype (discontinued
2025-05), Mixed Reality Portal (removed from Windows in 24H2).

Deprovisioning matters: a feature update re-provisions anything still in the provisioned list.

### Startup / tasks

- HKCU Run: `Docker Desktop`, `EpicGamesLauncher`, `Opera Browser Assistant`,
  `MicrosoftEdgeAutoLaunch_*` — removed.
- HKLM (32-bit) Run: `Adobe Creative Cloud`, `Adobe CCXProcess` — removed. CC still launches on
  demand; re-enable in CC → Preferences → General if the font/cloud-sync tray is wanted at logon.
- Startup folder: `Send to OneNote.lnk` — removed. `Tailscale.lnk` and the OBS `FLATULUS_ Service`
  link stay.
- Scheduled tasks: `Wintermute Auto Mode Switcher` (vLLM-era) — removed. `NahimicSvc32Run` /
  `NahimicSvc64Run` — disabled. Opera autoupdate ×2 — removed.
- `C:\Users\mdt\dev\wintermute\scripts\Auto-ModeSwitcher.ps1` left on disk (harmless, no
  trigger); safe to delete with the rest of `~/dev/wintermute` when convenient.

### Services

| Service | Before | After |
|---|---|---|
| NahimicService | Auto | **Disabled** (GameDAC / Razer Nommo are the audio path; Nahimic is a known stutter source) |
| DiagTrack | Auto | **Disabled** |
| Razer Chroma SDK Server / Service / Stream Server, Razer Game Manager Service 3 | Auto | Manual (Synapse starts them when it needs lighting) |
| Red Giant Service | Auto | Manual |
| HapticService (Interhaptics) | Auto | Manual |
| DellTechHub, DellClientManagementService | Auto | Manual (AWCC restarted DellTechHub on demand within minutes — fan profiles unaffected; re-check after reboot) |
| chromoting | Auto | removed with CRD |
| vmms / vmcompute | Auto / Manual | gone with Hyper-V |

### Windows features

`Microsoft-Hyper-V-All` and `Containers` disabled. `VirtualMachinePlatform` and
`Microsoft-Windows-Subsystem-Linux` kept — WSL2 (`Ubuntu-24.04`) runs on VMP alone. **Reboot
required** to finish. `HypervisorPlatform` was already off.

### Power

`powercfg /h off` — hiberfil.sys (25.6 GB) deleted. S3 sleep unchanged; Fast Startup was already
off (`HiberbootEnabled = 0`). Power plan left on **Balanced**: on this desktop Balanced already
boosts to full clocks under load, and the box has a fan-cycling history
(`Fix-FanCycling*.ps1`) that High Performance's 100 % minimum processor state would aggravate.

### Settings

- Content Delivery Manager: tips, Start suggestions, lock-screen overlay, silent app installs,
  pre-installed/OEM apps — off. Advertising ID off. Tailored experiences off. Start "recommendations" off.
- `~/.wslconfig` created: `memory=16GB`, `processors=8`, `swap=4GB`, `autoMemoryReclaim=gradual`,
  `sparseVhd=true`. Without it WSL2 could take 32 GB and never hand it back.
- GameDVR / Game Bar left on — the owner records with it (`~/Videos/Captures`).
- HAGS left at driver default.

### Disk

| Item | Freed |
|---|---|
| hiberfil.sys | 25.6 GB |
| Codex sandbox pip cache (`Packages\OpenAI.Codex_*\LocalCache\Local\pip\cache`) | 5.4 GB |
| NVIDIA DXCache entries untouched > 90 days (190 of 370 files) | 5.1 GB |
| Byte-identical duplicate downloads (`FotG_PC.3 (1).zip`, Fedora ISO `(1)`, TrackIR `(1)(2)(3)`, `windows-installer (1).zip`) | 7.2 GB |
| Docker Desktop + Cinema 4D 2024 + .NET SDK 8.0.301 + CRD + TigerVNC + Opera + Copilot | ~8 GB |
| NVIDIA app `UpdateFramework` driver download cache | 3.5 GB |
| `%LOCALAPPDATA%\Temp` (> 1 day), CrashDumps, npm `_cacache` | 1.4 GB |
| DISM `/StartComponentCleanup` (WinSxS) | not yet — DISM returned 0x800F0806 (CBS pending) because the Hyper-V removal is awaiting reboot; run after reboot (the script does it) |
| **Measured total** | **C: free 397.5 GB → 452.4 GB (+55 GB)** |

Things that look big but are **working data, not cruft** (left alone): `Steam\steamapps` 800 GB
(DCS alone is 425 GB), `Epic Games\AlanWake2` 108 GB, `C:\tools\rigsmith` 35 GB,
`AppData\Local\Claude-Data` 11 GB (Cowork VM), `ProgramData\NVIDIA\NGX` 4.8 GB (DLSS models),
`Netdata\var\cache` 2.3 GB (metrics DB), `Videos\Captures` 17 GB (archiver task moves them to
`/space` daily), remaining Downloads (originals of the ISOs/drivers — owner's call).

## Verification

```powershell
# No container runtime / Hyper-V
Get-Service com.docker.service, vmms, vmcompute -EA 0            # expect nothing
Get-CimInstance Win32_OptionalFeature | ? Name -in 'Microsoft-Hyper-V','Containers','VirtualMachinePlatform' | Select Name, InstallState   # 2,2,1 after reboot
wsl --list --verbose                                              # Ubuntu-24.04, VERSION 2, still boots
# Services
Get-Service NahimicService, DiagTrack | Select Name, StartType    # Disabled
Get-Service 'Razer*', 'Red Giant Service', HapticService, DellTechHub | Select Name, StartType   # Manual
# Startup
Get-CimInstance Win32_StartupCommand | Select Name                # Tailscale, OneDrive, Lists, HidHide updater, RtkAud, SecurityHealth, FLATULUS only
Get-ScheduledTask 'Wintermute Auto Mode Switcher' -EA 0           # expect nothing
# Power / disk
Test-Path C:\hiberfil.sys                                         # False
(Get-PSDrive C).Free / 1GB
# After reboot: AWCC fan profile still applies, NoMachine + Tailscale SSH reachable from akira
ansible -i ansible/inventory/hosts.yml wintermute -m win_ping
```

## Notes / follow-ups

- The `docker_prevention` Ansible role exists but is Linux-oriented; it did not catch the Windows
  reinstall. Candidate follow-up: a Windows task in that role (or in the `windows_optimize` role,
  which now removes the Docker Run entry on every run) that fails if `C:\Program Files\Docker`
  reappears.
- `Set-WorkstationMode.ps1 -Mode Development` still references `com.docker.service` and vLLM;
  it is legacy and should be trimmed or moved to `scripts/legacy/`.
- `Disable-WindowsServices-Complete.ps1` had already disabled `WSearch` and `SysMain`; both were
  still disabled — no regression there.
- Remaining Downloads originals (`FotG_PC.3.zip` 3.5 GB, two Fedora 43 ISOs 5.8 GB, two NVIDIA
  driver installers 1.8 GB) are the owner's to prune.
