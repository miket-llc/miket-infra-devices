.PHONY: help deploy-wintermute deploy-armitage rollback-wintermute rollback-armitage test-context test-burst test-nomachine test-nextcloud backup-configs health-check deploy-nomachine-servers deploy-nomachine-clients validate-nomachine rollback-nomachine deploy-nextcloud validate-nextcloud verify-tailscale deploy-ssh-config deploy-observability uninstall-netdata validate-observability deploy-basecamp validate-basecamp deploy-data-lifecycle validate-backups deploy-litellm validate-litellm deploy-ask-cli deploy-nodejs-nvm deploy-ai-tools update-ai-tools validate-ai-tools deploy-llm-client deploy-llm-client-canary validate-llm-client update-all update-all-check update-host verify-services setup-update-scheduling deploy-claude-agent validate-claude-agent deploy-openconnect-vpn validate-openconnect-vpn deploy-windows-optimize deploy-windows-optimize-check

# Configuration
WINTERMUTE_HOST ?= wintermute.tailnet.local
ARMITAGE_HOST ?= armitage.pangolin-vega.ts.net
AKIRA_HOST ?= akira.pangolin-vega.ts.net
LITELLM_PORT ?= 4000
VLLM_PORT ?= 8000

# Directories
LOGS_DIR := logs
ARTIFACTS_DIR := artifacts
BACKUP_DIR := backups
TESTS_DIR := tests

help:
	@echo "Available targets:"
	@echo ""
	@echo "LiteLLM Proxy (Akira):"
	@echo "  deploy-litellm          - Deploy LiteLLM proxy to Akira (routes to vLLM)"
	@echo "  validate-litellm        - Validate LiteLLM deployment on Akira"
	@echo "  deploy-ask-cli          - Deploy ask CLI to workstations"
	@echo ""
	@echo "Claude Discord Agent (akira):"
	@echo "  deploy-claude-agent        - Deploy Claude Discord agent as systemd service"
	@echo "  validate-claude-agent      - Check Claude agent is running"
	@echo ""
	@echo "LLM Client Tools (OpenHands):"
	@echo "  deploy-llm-client          - Deploy LLM client tools + OpenHands to workstations"
	@echo "  deploy-llm-client-canary   - Canary deployment (armitage + akira only)"
	@echo "  validate-llm-client        - Validate LLM client deployment"
	@echo ""
	@echo "vLLM (Legacy):"
	@echo "  deploy-wintermute       - Deploy vLLM updates to Wintermute"
	@echo "  deploy-armitage         - Deploy vLLM updates to Armitage"
	@echo "  rollback-wintermute     - Rollback Wintermute vLLM to previous config"
	@echo "  rollback-armitage       - Rollback Armitage vLLM to previous config"
	@echo ""
	@echo "NoMachine Remote Desktop:"
	@echo "  deploy-nomachine-servers   - Deploy NoMachine servers (Linux + Windows, disable RDP)"
	@echo "  deploy-nomachine-clients   - Deploy NoMachine clients (all platforms)"
	@echo "  validate-nomachine         - Validate NoMachine deployment (test all servers)"
	@echo "  rollback-nomachine         - Emergency rollback (re-enable RDP on Windows)"
	@echo ""
	@echo "Windows Performance Baseline:"
	@echo "  deploy-windows-optimize       - Debloat/perf baseline on Windows workstations (HOST=armitage for one)"
	@echo "  deploy-windows-optimize-check - Dry-run (--check --diff) of the above"
	@echo ""
	@echo "Nextcloud:"
	@echo "  deploy-nextcloud           - Deploy Nextcloud stack on akira"
	@echo "  validate-nextcloud         - Validate Nextcloud pure façade compliance"
	@echo "  test-nextcloud             - Run Nextcloud smoke tests"
	@echo ""
	@echo "Monitoring (Prometheus/Grafana):"
	@echo "  deploy-observability       - Deploy node_exporter + Prometheus/Grafana stack"
	@echo "  uninstall-netdata          - Remove Netdata from all hosts"
	@echo "  validate-observability     - Verify monitoring stack is healthy"
	@echo ""
	@echo "Basecamp (atom):"
	@echo "  deploy-basecamp            - Deploy basecamp/hacker node to atom (Sway/i3)"
	@echo "  validate-basecamp          - Validate basecamp deployment on atom"
	@echo ""
	@echo "Backups (B2 + Restic):"
	@echo "  deploy-data-lifecycle      - Deploy backup services (space-mirror, restic, restore-test)"
	@echo "  validate-backups           - Validate backup system is operational"
	@echo ""
	@echo "Dev Tools (Node.js/npm):"
	@echo "  deploy-nodejs-nvm          - Deploy nvm + Node.js (sudo-free npm install -g)"
	@echo ""
	@echo "AI Workstation Tools:"
	@echo "  deploy-ai-tools            - Install ChatGPT, Codex CLI, and Claude Code"
	@echo "  update-ai-tools            - Update the standard AI tools across workstations"
	@echo "  validate-ai-tools          - Verify the standard AI tools are present"
	@echo "  Optional: HOST=<name> limits any AI tools target to one workstation"
	@echo ""
	@echo "System Updates (Fedora):"
	@echo "  update-all              - Update all Fedora hosts (packages + Tailscale + services)"
	@echo "  update-all-check        - Dry-run updates (see what would change)"
	@echo "  update-host HOST=<name> - Update a single Fedora or macOS host (e.g., make update-host HOST=akira)"
	@echo "  verify-services         - Verify all services are running (no updates)"
	@echo "  setup-update-scheduling - Setup weekly automated updates on control node"
	@echo ""
	@echo "VPN (OpenConnect / Ellucian):"
	@echo "  deploy-openconnect-vpn     - Deploy OpenConnect VPN client to Fedora KDE workstations"
	@echo "  validate-openconnect-vpn   - Verify OpenConnect is installed on workstations"
	@echo ""
	@echo "Tailscale & SSH:"
	@echo "  verify-tailscale        - E2E verification of Tailscale mesh connectivity"
	@echo "  deploy-ssh-config       - Deploy standardized SSH config to workstations"
	@echo ""
	@echo "Utility:"
	@echo "  backup-configs          - Backup current configurations"
	@echo "  health-check            - Check health of all services"
	@echo "  test-context            - Run context window smoke tests"
	@echo "  test-burst              - Run burst load tests"
	@echo "  test-nomachine          - Run NoMachine connectivity smoke tests"
	@echo ""
	@echo "Environment variables:"
	@echo "  WINTERMUTE_HOST         - Wintermute hostname (default: wintermute.tailnet.local)"
	@echo "  ARMITAGE_HOST           - Armitage hostname (default: armitage.pangolin-vega.ts.net)"
	@echo "  AKIRA_HOST              - Akira hostname (default: akira.pangolin-vega.ts.net)"

# Create necessary directories
$(LOGS_DIR) $(ARTIFACTS_DIR) $(BACKUP_DIR):
	mkdir -p $@

# Backup configurations before deployment
backup-configs: $(BACKUP_DIR)
	@echo "Backing up configurations..."
	@timestamp=$$(date +%Y%m%d_%H%M%S); \
	mkdir -p $(BACKUP_DIR)/$$timestamp; \
	if [ -f devices/wintermute/config.yml ]; then \
		cp devices/wintermute/config.yml $(BACKUP_DIR)/$$timestamp/wintermute_config.yml; \
	fi; \
	if [ -f devices/armitage/config.yml ]; then \
		cp devices/armitage/config.yml $(BACKUP_DIR)/$$timestamp/armitage_config.yml; \
	fi; \
	if [ -f ansible/roles/litellm_proxy/templates/litellm.config.yaml.j2 ]; then \
		cp ansible/roles/litellm_proxy/templates/litellm.config.yaml.j2 $(BACKUP_DIR)/$$timestamp/litellm_config.yaml.j2; \
	fi; \
	if [ -f devices/wintermute/scripts/Start-VLLM.ps1 ]; then \
		cp devices/wintermute/scripts/Start-VLLM.ps1 $(BACKUP_DIR)/$$timestamp/wintermute_Start-VLLM.ps1; \
	fi; \
	if [ -f devices/armitage/scripts/Start-VLLM.ps1 ]; then \
		cp devices/armitage/scripts/Start-VLLM.ps1 $(BACKUP_DIR)/$$timestamp/armitage_Start-VLLM.ps1; \
	fi; \
	echo "Backups saved to $(BACKUP_DIR)/$$timestamp"

# Deploy Wintermute vLLM
deploy-wintermute: backup-configs $(LOGS_DIR)
	@echo "Deploying vLLM to Wintermute..."
	@echo "Note: This requires SSH access to Wintermute or manual execution of Start-VLLM.ps1"
	@echo "To deploy manually:"
	@echo "  1. SSH to Wintermute or use RDP"
	@echo "  2. Run: cd devices/wintermute/scripts && ./Start-VLLM.ps1 Restart"
	@echo "  3. Check logs: docker logs vllm-wintermute"
	@echo ""
	@echo "Or use WSL2:"
	@echo "  ssh wintermute 'cd /mnt/c/path/to/repo/devices/wintermute/scripts && bash vllm.sh restart'"
	@echo ""
	@echo "Waiting for service to be ready..."
	@sleep 5
	@$(MAKE) health-check-wintermute

# Deploy Armitage vLLM
deploy-armitage: backup-configs $(LOGS_DIR)
	@echo "Deploying vLLM to Armitage..."
	@echo "Note: This requires SSH access to Armitage or manual execution of Start-VLLM.ps1"
	@echo "To deploy manually:"
	@echo "  1. SSH to Armitage or use RDP"
	@echo "  2. Run: cd devices/armitage/scripts && ./Start-VLLM.ps1 Restart"
	@echo "  3. Check logs: docker logs vllm-armitage"
	@echo ""
	@echo "Waiting for service to be ready..."
	@sleep 5
	@$(MAKE) health-check-armitage

# Rollback Wintermute
rollback-wintermute: $(BACKUP_DIR)
	@echo "Available backups:"
	@ls -1t $(BACKUP_DIR) | head -5
	@echo ""
	@read -p "Enter backup timestamp to restore (YYYYMMDD_HHMMSS): " timestamp; \
	if [ -f $(BACKUP_DIR)/$$timestamp/wintermute_config.yml ]; then \
		cp $(BACKUP_DIR)/$$timestamp/wintermute_config.yml devices/wintermute/config.yml; \
		echo "Restored config.yml"; \
	fi; \
	if [ -f $(BACKUP_DIR)/$$timestamp/wintermute_Start-VLLM.ps1 ]; then \
		cp $(BACKUP_DIR)/$$timestamp/wintermute_Start-VLLM.ps1 devices/wintermute/scripts/Start-VLLM.ps1; \
		echo "Restored Start-VLLM.ps1"; \
	fi; \
	echo "Rollback complete. Restart vLLM manually."

# Rollback Armitage
rollback-armitage: $(BACKUP_DIR)
	@echo "Available backups:"
	@ls -1t $(BACKUP_DIR) | head -5
	@echo ""
	@read -p "Enter backup timestamp to restore (YYYYMMDD_HHMMSS): " timestamp; \
	if [ -f $(BACKUP_DIR)/$$timestamp/armitage_config.yml ]; then \
		cp $(BACKUP_DIR)/$$timestamp/armitage_config.yml devices/armitage/config.yml; \
		echo "Restored config.yml"; \
	fi; \
	if [ -f $(BACKUP_DIR)/$$timestamp/armitage_Start-VLLM.ps1 ]; then \
		cp $(BACKUP_DIR)/$$timestamp/armitage_Start-VLLM.ps1 devices/armitage/scripts/Start-VLLM.ps1; \
		echo "Restored Start-VLLM.ps1"; \
	fi; \
	echo "Rollback complete. Restart vLLM manually."

# Health checks
health-check-wintermute:
	@echo "Checking Wintermute vLLM health..."
	@curl -s -f http://$(WINTERMUTE_HOST):$(VLLM_PORT)/v1/models > /dev/null && \
		echo "✅ Wintermute vLLM is healthy" || \
		echo "❌ Wintermute vLLM health check failed"

health-check-armitage:
	@echo "Checking Armitage vLLM health..."
	@curl -s -f http://$(ARMITAGE_HOST):$(VLLM_PORT)/v1/models > /dev/null && \
		echo "✅ Armitage vLLM is healthy" || \
		echo "❌ Armitage vLLM health check failed"

health-check-proxy:
	@echo "Checking LiteLLM proxy health..."
	@curl -s -f http://$(AKIRA_HOST):$(LITELLM_PORT)/health > /dev/null && \
		echo "✅ LiteLLM proxy is healthy" || \
		echo "❌ LiteLLM proxy health check failed"

health-check: health-check-wintermute health-check-armitage health-check-proxy
	@echo ""
	@echo "All health checks complete"

# ========================================
# LiteLLM Proxy (Akira)
# ========================================

# Deploy LiteLLM proxy to Akira
deploy-litellm:
	@echo "========================================"
	@echo "LiteLLM Proxy Deployment (Akira)"
	@echo "========================================"
	@echo ""
	@echo "This will deploy LiteLLM proxy to Akira:"
	@echo "  ✓ Podman container with LiteLLM"
	@echo "  ✓ Routes to local vLLM on port 8000"
	@echo "  ✓ Exposed on port 4000 (tailnet only)"
	@echo "  ✓ Firewall configured for Tailscale CIDR"
	@echo ""
	@echo "Prerequisites:"
	@echo "  - vLLM must be running on akira:8000"
	@echo "  - Secrets synced from AKV (optional)"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/akira/deploy-litellm.yml
	@echo ""
	@echo "✅ LiteLLM deployed!"
	@echo ""
	@echo "Endpoint: http://akira.pangolin-vega.ts.net:4000/v1"
	@echo ""
	@echo "Test with:"
	@echo "  curl http://akira:4000/v1/models | jq '.data[].id'"
	@echo ""
	@echo "Client config:"
	@echo "  export ASK_BASE_URL=http://akira:4000"
	@echo "  export ASK_MODEL=default"

# Validate LiteLLM deployment
validate-litellm:
	@echo "========================================"
	@echo "LiteLLM Deployment Validation"
	@echo "========================================"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/akira/validate-litellm.yml
	@echo ""
	@echo "✅ Validation complete!"

# Deploy ask CLI to workstations
deploy-ask-cli:
	@echo "========================================"
	@echo "ask-cli Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will deploy the ask CLI to Linux workstations:"
	@echo "  ✓ /usr/local/bin/ask script"
	@echo "  ✓ Environment variables configured"
	@echo "  ✓ Points to http://akira:4000"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-ask-cli.yml
	@echo ""
	@echo "✅ ask-cli deployed!"
	@echo ""
	@echo "Usage:"
	@echo "  ask 'your question here'"
	@echo "  ask --list-models"
	@echo "  ask -m akira/qwen2.5-7b 'explain this'"

# ========================================
# Claude Discord Agent
# ========================================
deploy-claude-agent:
	@echo "========================================"
	@echo "Claude Discord Agent Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will deploy the Claude Discord agent on akira:"
	@echo "  ✓ systemd user service (claude-discord-agent)"
	@echo "  ✓ loginctl linger (survives logout)"
	@echo "  ✓ auto-restart on failure"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-claude-agent.yml --limit akira
	@echo ""
	@echo "✅ Claude Discord agent deployed!"
	@echo ""
	@echo "Management:"
	@echo "  systemctl --user status claude-discord-agent"
	@echo "  journalctl --user -u claude-discord-agent -f"
	@echo "  systemctl --user restart claude-discord-agent"

validate-claude-agent:
	@echo "Checking Claude Discord agent on akira..."
	@systemctl --user is-active claude-discord-agent && echo "✅ Running" || echo "❌ Not running"
	@journalctl --user -u claude-discord-agent --since "5 min ago" --no-pager -n 5 2>/dev/null || true

# Quick health check for LiteLLM on Akira
health-check-litellm:
	@echo "Checking LiteLLM health on Akira..."
	@curl -s -f http://$(AKIRA_HOST):$(LITELLM_PORT)/health > /dev/null && \
		echo "✅ LiteLLM is healthy" || \
		echo "❌ LiteLLM health check failed"
	@echo ""
	@echo "Available models:"
	@curl -s http://$(AKIRA_HOST):$(LITELLM_PORT)/v1/models 2>/dev/null | jq -r '.data[].id' || echo "(failed to fetch models)"

# Test targets
test-context: $(ARTIFACTS_DIR)
	@echo "Running context window smoke tests..."
	@python3 $(TESTS_DIR)/context_smoke.py || echo "Tests failed - check $(ARTIFACTS_DIR)/context_test_results.csv"

test-burst: $(ARTIFACTS_DIR)
	@echo "Running burst load tests..."
	@python3 $(TESTS_DIR)/burst_test.py || echo "Burst tests failed - check $(ARTIFACTS_DIR)/burst_test_results.csv"

test-nomachine: $(ARTIFACTS_DIR)
	@echo "Running NoMachine connectivity smoke tests..."
	@python3 $(TESTS_DIR)/nomachine_smoke.py || echo "NoMachine tests failed - check $(ARTIFACTS_DIR)/nomachine_smoke_test_results.csv"

# ========================================
# NoMachine Remote Desktop Deployment
# ========================================

# Deploy NoMachine servers (Linux + Windows) and disable RDP/VNC
deploy-nomachine-servers:
	@echo "========================================"
	@echo "NoMachine Server Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will:"
	@echo "  ✓ Install NoMachine on akira (Linux)"
	@echo "  ✓ Install NoMachine on wintermute, armitage (Windows)"
	@echo "  ✓ Remove VNC completely from Linux"
	@echo "  ✓ Disable RDP on Windows"
	@echo "  ✓ Configure firewalls for Tailscale-only access"
	@echo ""
	@read -p "Continue? (y/N): " confirm; \
	if [ "$$confirm" = "y" ] || [ "$$confirm" = "Y" ]; then \
		echo "Deploying NoMachine servers..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/remote_server.yml --ask-vault-pass; \
	else \
		echo "Deployment cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ NoMachine servers deployed!"
	@echo "Run 'make validate-nomachine' to verify deployment"

# Deploy NoMachine clients to all platforms
deploy-nomachine-clients:
	@echo "========================================"
	@echo "NoMachine Client Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will install NoMachine client on:"
	@echo "  - count-zero (macOS)"
	@echo "  - wintermute, armitage (Windows)"
	@echo "  - akira (Linux)"
	@echo ""
	@read -p "Continue? (y/N): " confirm; \
	if [ "$$confirm" = "y" ] || [ "$$confirm" = "Y" ]; then \
		echo "Deploying NoMachine clients..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/remote_clients_nomachine.yml --ask-vault-pass; \
	else \
		echo "Deployment cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ NoMachine clients deployed!"
	@echo ""
	@echo "Connection info:"
	@echo "  akira:      akira.pangolin-vega.ts.net:4000"
	@echo "  wintermute: wintermute.pangolin-vega.ts.net:4000"
	@echo "  armitage:   armitage.pangolin-vega.ts.net:4000"

# Validate NoMachine deployment
validate-nomachine:
	@echo "========================================"
	@echo "NoMachine Deployment Validation"
	@echo "========================================"
	@echo ""
	@cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/validate_nomachine_deployment.yml --ask-vault-pass
	@echo ""
	@echo "✅ Validation complete!"

# Emergency rollback - re-enable RDP on Windows
rollback-nomachine:
	@echo "========================================"
	@echo "⚠️  EMERGENCY ROLLBACK"
	@echo "========================================"
	@echo ""
	@echo "This will RE-ENABLE RDP on Windows hosts."
	@echo "NoMachine will remain installed."
	@echo "VNC will NOT be restored on Linux."
	@echo ""
	@read -p "Are you sure? (yes/N): " confirm; \
	if [ "$$confirm" = "yes" ]; then \
		echo "Rolling back..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/rollback_nomachine.yml --ask-vault-pass; \
	else \
		echo "Rollback cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ Rollback complete. RDP is re-enabled on Windows."

# ========================================
# Windows Performance Baseline
# ========================================

# Debloat/performance baseline for Windows workstations (windows_optimize role).
# Re-run after Windows feature updates. HOST=armitage limits to one machine.
deploy-windows-optimize:
	@set -a && . /etc/ansible/windows-automation.env && set +a; \
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/optimize-windows.yml $(if $(HOST),--limit $(HOST))

deploy-windows-optimize-check:
	@set -a && . /etc/ansible/windows-automation.env && set +a; \
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/optimize-windows.yml --check --diff $(if $(HOST),--limit $(HOST))

# ========================================
# Nextcloud Deployment
# ========================================

# Run Nextcloud smoke tests
test-nextcloud: $(ARTIFACTS_DIR)
	@echo "Running Nextcloud pure façade smoke tests..."
	@python3 $(TESTS_DIR)/nextcloud_smoke.py || echo "Nextcloud tests failed - check $(ARTIFACTS_DIR)/nextcloud_smoke_test_results.json"

# Deploy Nextcloud stack on akira
deploy-nextcloud:
	@echo "========================================"
	@echo "Nextcloud Stack Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will deploy Nextcloud as a pure façade over /space:"
	@echo "  ✓ Docker Compose stack (Nextcloud + PostgreSQL + Redis)"
	@echo "  ✓ External storage mounts to /space/mike"
	@echo "  ✓ Skeleton files disabled (no welcome content)"
	@echo "  ✓ Home sweeper for stray file detection"
	@echo "  ✓ M365 sync and database backup timers"
	@echo ""
	@read -p "Continue? (y/N): " confirm; \
	if [ "$$confirm" = "y" ] || [ "$$confirm" = "Y" ]; then \
		echo "Deploying Nextcloud..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/akira/deploy-nextcloud.yml --limit akira --ask-vault-pass; \
	else \
		echo "Deployment cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ Nextcloud deployed!"
	@echo "Run 'make validate-nextcloud' to verify pure façade compliance"

# Validate Nextcloud pure façade compliance
validate-nextcloud:
	@echo "========================================"
	@echo "Nextcloud Pure Façade Validation"
	@echo "========================================"
	@echo ""
	@echo "Checking Nextcloud container status..."
	@docker ps --filter "name=nextcloud-app" --format "Status: {{.Status}}"
	@echo ""
	@echo "Checking skeleton directory configuration..."
	@docker exec nextcloud-app php occ config:system:get skeletondirectory 2>/dev/null || echo "(empty - correct for pure façade)"
	@echo ""
	@echo "Listing external storage mounts..."
	@docker exec nextcloud-app php occ files_external:list
	@echo ""
	@echo "Checking systemd timers..."
	@systemctl is-active nextcloud-home-sweeper.timer || echo "home-sweeper: inactive"
	@systemctl is-active nextcloud-m365-sync.timer || echo "m365-sync: inactive"
	@systemctl is-active nextcloud-db-backup.timer || echo "db-backup: inactive"
	@echo ""
	@echo "Running smoke tests..."
	@python3 $(TESTS_DIR)/nextcloud_smoke.py

# ========================================
# VPN (OpenConnect / Ellucian)
# ========================================

deploy-openconnect-vpn:
	@echo "========================================"
	@echo "OpenConnect VPN Deployment"
	@echo "========================================"
	@echo ""
	@echo "Deploying to Fedora KDE workstations:"
	@echo "  - openconnect + NetworkManager plugin"
	@echo "  - NetworkManager VPN profile (Ellucian)"
	@echo "  - vpn-ellucian convenience script"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-openconnect-vpn.yml

validate-openconnect-vpn:
	@echo "Checking OpenConnect on Fedora KDE workstations..."
	@cd ansible && ansible fedora_kde_workstations -m command -a "rpm -q openconnect" --one-line 2>/dev/null || echo "Run deploy-openconnect-vpn first."

# ========================================
# Tailscale & SSH Configuration
# ========================================

# E2E verification of Tailscale mesh connectivity
verify-tailscale:
	@echo "========================================"
	@echo "Tailscale E2E Verification"
	@echo "========================================"
	@echo ""
	@./scripts/verify-tailscale-e2e.sh

# Quick verification (skip SSH auth tests)
verify-tailscale-quick:
	@./scripts/verify-tailscale-e2e.sh --quick

# Deploy standardized SSH config to workstations
deploy-ssh-config:
	@echo "========================================"
	@echo "SSH Config Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will deploy standardized SSH config to all workstations:"
	@echo "  - Consistent user mappings (mdt for Linux/Windows, miket for macOS)"
	@echo "  - Tailscale hostnames configured"
	@echo "  - 1Password SSH agent on macOS"
	@echo ""
	@read -p "Continue? (y/N): " confirm; \
	if [ "$$confirm" = "y" ] || [ "$$confirm" = "Y" ]; then \
		echo "Deploying SSH config..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-ssh-config.yml; \
	else \
		echo "Deployment cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ SSH config deployed!"

# ========================================
# Monitoring (Prometheus/Grafana)
# ========================================

# Deploy full observability stack (node_exporter + Prometheus/Grafana)
deploy-observability:
	@echo "========================================"
	@echo "Observability Stack Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will:"
	@echo "  ✓ Deploy node_exporter to all Linux servers"
	@echo "  ✓ Deploy Prometheus + Grafana + Blackbox to Akira"
	@echo "  ✓ Configure firewall rules for Tailscale-only access"
	@echo "  ✓ Provision dashboards automatically"
	@echo ""
	@read -p "Continue? (y/N): " confirm; \
	if [ "$$confirm" = "y" ] || [ "$$confirm" = "Y" ]; then \
		echo "Deploying observability stack..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-observability.yml; \
	else \
		echo "Deployment cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ Observability stack deployed!"
	@echo ""
	@echo "Access (Tailnet only):"
	@echo "  Grafana:    http://akira.pangolin-vega.ts.net:3000"
	@echo "  Prometheus: http://akira.pangolin-vega.ts.net:9090"

# Uninstall Netdata from all hosts
uninstall-netdata:
	@echo "========================================"
	@echo "⚠️  Netdata Uninstall"
	@echo "========================================"
	@echo ""
	@echo "This will remove Netdata from all managed hosts:"
	@echo "  - Stop and disable netdata service"
	@echo "  - Unclaim from Netdata Cloud"
	@echo "  - Remove packages and configuration"
	@echo "  - Clean up firewall rules for port 19999"
	@echo ""
	@read -p "Are you sure? (yes/N): " confirm; \
	if [ "$$confirm" = "yes" ]; then \
		echo "Uninstalling Netdata..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/uninstall-netdata.yml; \
	else \
		echo "Uninstall cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ Netdata removed from all hosts"

# Validate observability stack
validate-observability:
	@echo "========================================"
	@echo "Observability Stack Validation"
	@echo "========================================"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-observability.yml --tags verify
	@echo ""
	@echo "✅ Validation complete!"

# ========================================
# Basecamp (atom) Deployment
# ========================================

# Deploy basecamp/hacker node to atom
deploy-basecamp:
	@echo "========================================"
	@echo "Basecamp Node Deployment (atom)"
	@echo "========================================"
	@echo ""
	@echo "This will deploy the basecamp/hacker node configuration to atom:"
	@echo "  ✓ Sway (Wayland) + i3 (X11) tiling window managers"
	@echo "  ✓ greetd/SDDM session selection"
	@echo "  ✓ Networking tools (tcpdump, nmap, wireshark-cli)"
	@echo "  ✓ SDR tools (gqrx, rtl-sdr)"
	@echo "  ✓ Serial tools (screen, minicom)"
	@echo "  ✓ ~/basecamp directory with helper scripts"
	@echo "  ✓ SSH hardening (key-only, no root)"
	@echo "  ✓ Tailnet-only firewall"
	@echo ""
	@echo "Hardware: ThinkPad X1 Carbon (2C/4T, 8GB RAM)"
	@echo "Note: SDRangel omitted due to resource constraints"
	@echo ""
	@read -p "Continue? (y/N): " confirm; \
	if [ "$$confirm" = "y" ] || [ "$$confirm" = "Y" ]; then \
		echo "Deploying basecamp..."; \
		cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/atom/deploy-basecamp.yml; \
	else \
		echo "Deployment cancelled."; \
		exit 1; \
	fi
	@echo ""
	@echo "✅ Basecamp deployed to atom!"
	@echo ""
	@echo "Next steps:"
	@echo "  1. Reboot atom: ssh atom.pangolin-vega.ts.net 'sudo reboot'"
	@echo "  2. Select Sway or i3 at login screen"
	@echo "  3. Run: basecamp-status"

# Validate basecamp deployment
validate-basecamp:
	@echo "========================================"
	@echo "Basecamp Deployment Validation"
	@echo "========================================"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/atom/validate-basecamp.yml
	@echo ""
	@echo "✅ Validation complete!"

# ========================================
# Bulletproof Backups (B2 + Restic)
# ========================================

# Deploy data lifecycle (backup services)
deploy-data-lifecycle:
	@echo "========================================"
	@echo "Data Lifecycle Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will deploy backup services:"
	@echo "  ✓ space-mirror (akira): /space → B2 daily mirror"
	@echo "  ✓ flux-backup (akira): /flux → B2 restic snapshots"
	@echo "  ✓ restic-check: Integrity verification"
	@echo "  ✓ restore-test: Weekly automated restore drill"
	@echo "  ✓ failure-notify: OnFailure webhook hooks"
	@echo ""
	@echo "Prerequisites:"
	@echo "  - Secrets synced from AKV (run: make sync-secrets)"
	@echo "  - /space mounted on akira"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/akira/deploy-data-lifecycle.yml
	@echo ""
	@echo "✅ Data lifecycle services deployed!"
	@echo ""
	@echo "Verify with: make validate-backups"
	@echo "Runbook: docs/runbooks/BACKUPS_B2_AND_RESTORE.md"

# Validate backup system
validate-backups:
	@echo "========================================"
	@echo "Backup System Validation"
	@echo "========================================"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/validate-backups.yml
	@echo ""
	@echo "✅ Validation complete!"
	@echo ""
	@echo "Runbook: docs/runbooks/BACKUPS_B2_AND_RESTORE.md"

# ========================================
# Dev Tools (Node.js/npm via nvm)
# ========================================

# Deploy nvm + Node.js for sudo-free npm global packages
deploy-nodejs-nvm:
	@echo "========================================"
	@echo "Node.js (nvm) Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will deploy nvm and Node.js to Linux servers:"
	@echo "  ✓ nvm installed to ~/.nvm"
	@echo "  ✓ Node.js LTS installed via nvm"
	@echo "  ✓ No sudo required for npm install -g"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-nodejs-nvm.yml
	@echo ""
	@echo "✅ Node.js (nvm) deployed!"
	@echo ""
	@echo "Usage:"
	@echo "  source ~/.bashrc  # or ~/.zshrc"
	@echo "  npm install -g <package>  # no sudo needed!"
	@echo "  AI tools: make deploy-ai-tools"

# ========================================
# Standard AI Workstation Tools
# ========================================

deploy-ai-tools:
	@echo "Deploying ChatGPT, Codex CLI, and Claude Code to managed workstations..."
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-ai-workstation-tools.yml $(if $(HOST),--limit $(HOST),)

update-ai-tools:
	@echo "Updating ChatGPT, Codex CLI, and Claude Code on managed workstations..."
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-ai-workstation-tools.yml $(if $(HOST),--limit $(HOST),) -e ai_workstation_tools_update=true

validate-ai-tools:
	@echo "Validating ChatGPT, Codex CLI, and Claude Code on managed workstations..."
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/deploy-ai-workstation-tools.yml $(if $(HOST),--limit $(HOST),) --tags verify

# ========================================
# LLM Client Tools (OpenHands)
# ========================================

# Deploy LLM client tools and OpenHands to all client nodes
deploy-llm-client:
	@echo "========================================"
	@echo "LLM Client Tools + OpenHands Deployment"
	@echo "========================================"
	@echo ""
	@echo "This will deploy to all LLM client nodes:"
	@echo "  ✓ LLM Contract (/etc/miket/llm/contract.json)"
	@echo "  ✓ llm-env wrapper script"
	@echo "  ✓ llm-doctor diagnostics"
	@echo "  ✓ oh (OpenHands) wrapper"
	@echo "  ✓ OpenHands via uv"
	@echo ""
	@echo "Gateway: http://akira.pangolin-vega.ts.net:4000/v1"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/llm-client.yml
	@echo ""
	@echo "✅ LLM Client Tools deployed!"
	@echo ""
	@echo "Usage:"
	@echo "  oh serve              # Start OpenHands (coder role)"
	@echo "  oh serve --mount-cwd  # With current directory mounted"
	@echo "  llm-env coder         # Print env vars for coder role"
	@echo "  llm-doctor            # Run diagnostics"
	@echo ""
	@echo "Runbook: docs/runbooks/OPENHANDS_USAGE.md"

# Canary deployment (armitage + akira only)
deploy-llm-client-canary:
	@echo "========================================"
	@echo "LLM Client Tools - CANARY Deployment"
	@echo "========================================"
	@echo ""
	@echo "Deploying to canary hosts only:"
	@echo "  - armitage (Windows workstation)"
	@echo "  - akira (AI workstation)"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/llm-client.yml --limit armitage,akira
	@echo ""
	@echo "✅ Canary deployment complete!"
	@echo ""
	@echo "Verify with: make validate-llm-client"

# Validate LLM client deployment
validate-llm-client:
	@echo "========================================"
	@echo "LLM Client Validation"
	@echo "========================================"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/llm-client.yml --tags validate
	@echo ""
	@echo "✅ Validation complete!"

# ========================================
# System Updates (Fedora)
# ========================================

# Update all Fedora hosts (security + packages + services)
update-all:
	@echo "========================================"
	@echo "System Updates - All Fedora Hosts"
	@echo "========================================"
	@echo ""
	@echo "This will:"
	@echo "  ✓ Update dnf packages (security + critical)"
	@echo "  ✓ Update Tailscale"
	@echo "  ✓ Clean up old kernels"
	@echo "  ✓ Verify all services are running"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/updates/fedora-updates.yml
	@echo ""
	@echo "✅ Updates complete!"

# Update all hosts (dry-run first)
update-all-check:
	@echo "========================================"
	@echo "System Updates - DRY RUN"
	@echo "========================================"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/updates/fedora-updates.yml --check --diff
	@echo ""
	@echo "✅ Dry run complete - review changes above"

# Update a single host
update-host:
	@echo "========================================"
	@echo "System Updates - Single Host"
	@echo "========================================"
	@echo ""
	@echo "Usage: make update-host HOST=<hostname>"
	@echo "Example: make update-host HOST=akira"
	@echo ""
ifndef HOST
	$(error HOST is not set. Usage: make update-host HOST=akira)
endif
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/updates/fedora-updates.yml --limit $(HOST)
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/updates/macos-updates.yml --limit $(HOST)
	@echo ""
	@echo "✅ Updates complete for $(HOST)!"

# Verify services only (no updates)
verify-services:
	@echo "========================================"
	@echo "Service Verification - All Hosts"
	@echo "========================================"
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/updates/fedora-updates.yml --tags services,verify
	@echo ""
	@echo "✅ Service verification complete!"

# Setup automated update scheduling on control node
setup-update-scheduling:
	@echo "========================================"
	@echo "Setup Automated Update Scheduling"
	@echo "========================================"
	@echo ""
	@echo "This will create a systemd timer on akira (control node) to run"
	@echo "weekly updates every Sunday at 2 AM."
	@echo ""
	cd ansible && ansible-playbook -i inventory/hosts.yml playbooks/setup-update-scheduling.yml --limit akira
	@echo ""
	@echo "✅ Scheduling configured!"
	@echo ""
	@echo "Check timer status: systemctl list-timers system-updates.timer"
