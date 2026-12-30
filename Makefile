INVENTORY ?= inventory/hosts.ini
ANSIBLE   ?= ansible
PLAYBOOK  ?= ansible-playbook
ARGS      ?=

KEY ?=

KUBECTL = env KUBECONFIG=/etc/rancher/rke2/rke2.yaml /var/lib/rancher/rke2/bin/kubectl

.DEFAULT_GOAL := help
.PHONY: help check check-ips ssh-add ssh-check ssh-copy ips ping syntax lint prepare master join all hostnames nodes pods rancher clean

help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage: make \033[36m<target>\033[0m [ARGS=\"-K\"]\n\n"} /^[a-zA-Z_-]+:.*##/ {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo

check: ## Check that ansible is installed
	@command -v $(PLAYBOOK) >/dev/null || { echo "ansible not found: sudo apt install ansible"; exit 1; }
	@$(PLAYBOOK) --version 2>/dev/null | head -n1

ssh-add: ## Load your SSH key into ssh-agent (KEY=~/.ssh/id_ed25519 to pick one)
	@ssh-add $(KEY)
	@ssh-add -l

ssh-check: ## Check a key is loaded in ssh-agent (ssh-add -l)
	@if [ -n "$(SKIP_SSH_CHECK)" ]; then exit 0; fi; \
	ssh-add -l >/dev/null 2>&1; rc=$$?; \
	if [ $$rc -eq 0 ]; then echo "ssh-agent OK:"; ssh-add -l; \
	elif [ $$rc -eq 1 ]; then echo "ssh-agent has no key loaded. Run: make ssh-add"; exit 1; \
	else echo "No ssh-agent found. Run: eval \$$(ssh-agent) && make ssh-add"; exit 1; fi

ssh-copy: check check-ips ssh-check ## Copy your public key to all nodes (asks the SSH password once per node)
	@python3 scripts/ssh-copy.py $(INVENTORY)

ips: ## Ask for the IP of each node and save it in the inventory
	@python3 scripts/set-ips.py $(INVENTORY)

check-ips:
	@if grep -q CHANGE_ME $(INVENTORY); then echo "Inventory still has CHANGE_ME. Run: make ips"; exit 1; fi

ping: check check-ips ssh-check ## Test SSH + sudo access to all nodes
	$(ANSIBLE) all -i $(INVENTORY) -m ping $(ARGS)

syntax: check ## Syntax-check all playbooks
	$(PLAYBOOK) -i $(INVENTORY) playbooks/00-prepare-nodes.yml --syntax-check
	$(PLAYBOOK) -i $(INVENTORY) playbooks/01-rancher-master.yml --syntax-check
	$(PLAYBOOK) -i $(INVENTORY) playbooks/02-rancher-master-join.yml --syntax-check

lint: ## Lint playbooks (needs ansible-lint)
	ansible-lint playbooks/

prepare: check check-ips ssh-check ## 00 - Set hostnames (kube-master-N) and /etc/hosts on all nodes
	$(PLAYBOOK) -i $(INVENTORY) playbooks/00-prepare-nodes.yml $(ARGS)

master: check check-ips ssh-check ## 01 - First master: kubectl + RKE2 + Helm + cert-manager + Rancher
	$(PLAYBOOK) -i $(INVENTORY) playbooks/01-rancher-master.yml $(ARGS)

join: check check-ips ssh-check ## 02 - Join the extra masters to the first master
	$(PLAYBOOK) -i $(INVENTORY) playbooks/02-rancher-master-join.yml $(ARGS)

all: prepare master join ## Run 00, 01, then 02

hostnames: ## Show hostname and /etc/hosts cluster block of every node
	$(ANSIBLE) all -i $(INVENTORY) -m shell -a "hostname; grep -A8 'ANSIBLE RANCHER' /etc/hosts" $(ARGS)

nodes: ## Show cluster nodes (from the first master)
	$(ANSIBLE) "rancher_master[0]" -i $(INVENTORY) -b -m command -a "$(KUBECTL) get nodes -o wide" $(ARGS)

pods: ## Show all pods (from the first master)
	$(ANSIBLE) "rancher_master[0]" -i $(INVENTORY) -b -m command -a "$(KUBECTL) get pods -A" $(ARGS)

rancher: ## Show Rancher deployment status
	$(ANSIBLE) "rancher_master[0]" -i $(INVENTORY) -b -m command -a "$(KUBECTL) -n cattle-system get deploy,pods" $(ARGS)

clean: ## Remove retry/log files
	rm -f *.retry *.log
