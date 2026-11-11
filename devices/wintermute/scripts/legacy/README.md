# Legacy Scripts - DO NOT USE

**Status:** DEPRECATED  
**Date:** 2025-12-03

## Docker Scripts - BANNED

The following Docker-related scripts are deprecated and should NOT be used:

- `Check-DockerStatus.ps1` - Docker is banned
- `Diagnose-DockerWSL.ps1` - Docker is banned
- `Remove-Docker-Complete.ps1` - Use `docker_prevention` Ansible role instead
- `Reset-DockerWSL.ps1` - Docker is banned
- `Stop-Docker.ps1` - Docker is banned
- `Debug-DockerNvidia.ps1` - Docker is banned

## Podman / vLLM / Ollama Scripts - RETIRED 2026-10-13

Podman Desktop, the Podman CLI, the `podman-machine-default` WSL distro, Ollama and all
local model weights were removed from wintermute on 2026-10-13. The host no longer runs
any container runtime or local inference; LLM access goes through the LiteLLM gateway on
akira (`:4000`). These scripts are kept for reference only:

- `Start-VLLM.ps1` - vLLM container manager (Docker-era)
- `vllm.sh` - vLLM container manager for WSL2
- `Stop-PodmanDesktop.ps1` - Podman Desktop process killer
- `Install-NvidiaContainerToolkit.ps1` / `MANUAL_NVIDIA_INSTALL.md` - NVIDIA Container Toolkit in WSL2

## Why These Are Here

These scripts are retained for historical reference only. Docker was removed from all
PHC systems on 2025-12-03. The approved container runtime is **Podman**.

## What To Use Instead

| Old (Docker) | New (Podman) |
|--------------|--------------|
| Docker Desktop | Podman Desktop |
| `docker ps` | `podman ps` |
| `docker run` | `podman run` |
| WSL2 Docker integration | WSL2 Podman |

## Automation

To enforce Docker prevention, use the Ansible role:

```bash
ansible-playbook playbooks/docker-prevention.yml --limit wintermute
```

## See Also

- [Container Runtime Standard](../../../../docs/reference/CONTAINERS_RUNTIME_STANDARD.md)
- [Docker Prevention Role](../../../../ansible/roles/docker_prevention/README.md)
