# Rancher on RKE2 with Ansible

Deploy a Rancher management cluster on RKE2 using two playbooks and a Makefile.

| Step | Playbook | What it does |
|------|----------|--------------|
| 00 | `playbooks/00-prepare-nodes.yml` | All nodes: set hostnames (`kube-master-1`, `-2`, `-3`) and fill `/etc/hosts` on every node |
| 01 | `playbooks/01-rancher-master.yml` | First master: kubectl, RKE2 server, kubeconfig, Helm, cert-manager, **Rancher** |
| 02 | `playbooks/02-rancher-master-join.yml` | Extra masters: install RKE2 and join the first master (token is fetched automatically) |

## Project layout

```
rancher-rke2/
├── Makefile                          # shortcuts (run `make help`)
├── ansible.cfg                       # defaults (inventory path, ssh options)
├── inventory/
│   └── hosts.ini                     # your nodes (IPs can be filled in later)
├── scripts/
│   ├── set-ips.py                    # asks for each node IP (make ips)
│   └── ssh-copy.py                   # copies your SSH key to all nodes (make ssh-copy)
└── playbooks/
    ├── 00-prepare-nodes.yml
    ├── 01-rancher-master.yml
    └── 02-rancher-master-join.yml
```

## Requirements

**Control machine** (where you run `make`)
- Ansible (`sudo apt install ansible`)
- An SSH key loaded in **ssh-agent** (see [SSH without a key file](#ssh-without-a-key-file))

**Nodes**
- Ubuntu (tested layout assumes the `ubuntu` user, change in `inventory/hosts.ini`)
- User with `sudo` rights
- Internet access (kubectl, RKE2, Helm, charts)
- Open ports between masters: `9345`, `6443`, `2379-2380`, `10250`
- A DNS name for Rancher pointing to the first master (or a `/etc/hosts` entry on your laptop)

## Quick start

1. **Set the node names and IPs**

   The inventory has the node names. The IPs start as `CHANGE_ME` because they are usually assigned automatically (DHCP), so you can fill them in **later**, once the VMs are up and you know their IPs:

   ```bash
   make ips
   ```

   It asks for the IP (or DNS name) of each node and saves it in `inventory/hosts.ini`. You can also edit the file by hand:

   ```ini
   [rancher_master]
   kube-master-1 ansible_host=192.168.1.50

   [rancher_master_join]
   kube-master-2 ansible_host=192.168.1.51
   kube-master-3 ansible_host=192.168.1.52

   [all:vars]
   ansible_user=ubuntu
   ```

   The name on each line (`kube-master-1`, ...) becomes the **real hostname** of the VM and the Kubernetes node name. Use lowercase letters, digits and dashes only.

   `ansible_host` is only used to reach the VM over SSH, so a DNS name works too. The playbooks read the **real IPs from the nodes themselves** when they write `/etc/hosts` and the RKE2 config. Until no `CHANGE_ME` is left, `make ping`, `prepare`, `master` and `join` stop with a reminder.

2. **Load your SSH key into ssh-agent** (once per terminal session)

   ```bash
   eval $(ssh-agent)   # only if no agent is running yet
   make ssh-add        # or: ssh-add ~/.ssh/id_ed25519
   ssh-add -l          # list loaded keys
   ```

   First time only, copy your public key to the nodes (asks each node's SSH password once):

   ```bash
   make ssh-copy
   ```

3. **Test the connection**

   ```bash
   make ping
   ```

4. **Set hostnames and `/etc/hosts` on every node**

   ```bash
   make prepare
   make hostnames   # optional: verify
   ```

5. **Build the first master + Rancher**

   ```bash
   make master
   ```

6. **Join the other masters**

   ```bash
   make join
   ```

   Or run all three steps at once with `make all`.

7. **Check the cluster**

   ```bash
   make nodes
   make rancher
   ```

If `sudo` needs a password on your nodes, add `ARGS="-K"`:

```bash
make master ARGS="-K"
```

## SSH without a key file

The project never needs a path to a private key. Ansible uses whatever key is loaded in **ssh-agent**, so there is no `-i key` and no `ansible_ssh_private_key_file` anywhere.

```bash
eval $(ssh-agent)    # start an agent if you don't have one
make ssh-add         # load your default key (KEY=~/.ssh/id_ed25519 to pick one)
ssh-add -l           # check: lists the loaded keys
make ssh-copy        # first time only: install your public key on the nodes
make ping            # runs without any key option
```

`make ping`, `prepare`, `master` and `join` run `ssh-add -l` first (`make ssh-check`) and stop with a hint if no key is loaded. If you use password login instead, skip the check:

```bash
make master SKIP_SSH_CHECK=1 ARGS="-k -K"
```

If your key has a passphrase, `ssh-add` asks for it once and then Ansible runs without prompting. On a desktop, the agent usually starts for you; on macOS use `ssh-add --apple-use-keychain`.

## Questions asked when you run the playbooks

**`make prepare`** (playbook 00)

| Prompt | Example | Notes |
|--------|---------|-------|
| Rancher hostname for `/etc/hosts` | `rancher.example.com` | Optional. Maps the name to the first master IP on every node. Empty means skip |

After it runs, every node has this block in `/etc/hosts`:

```
10.0.0.10 kube-master-1
10.0.0.11 kube-master-2
10.0.0.12 kube-master-3
10.0.0.10 rancher.example.com
```

**`make master`** (playbook 01)

| Prompt | Example | Notes |
|--------|---------|-------|
| Rancher version | `2.9.3` | Rancher Helm chart version |
| Rancher hostname | `rancher.example.com` | Also added to the RKE2 `tls-san` |
| RKE2 shared secret token | `my-shared-secret` | Hidden input |
| Rancher bootstrap password | | Hidden input, first admin login |

**`make join`** (playbook 02)

| Prompt | Example | Notes |
|--------|---------|-------|
| RKE2 version | `v1.30.4+rke2r1` | Must match the first master. Empty means latest stable |
| First master IP | `10.0.0.10` | Empty means it is detected automatically from the first master |

The join token is read automatically from the first master (`/var/lib/rancher/rke2/server/node-token`). You never have to copy it.

## Make targets

| Command | Description |
|---------|-------------|
| `make help` | List all targets |
| `make check` | Check that Ansible is installed |
| `make ssh-add` | Load your SSH key into ssh-agent (`KEY=...` to choose a key) |
| `make ssh-check` | Check a key is loaded (`ssh-add -l`) |
| `make ssh-copy` | Copy your public key to all nodes |
| `make ips` | Ask for the IP of each node and save it in the inventory |
| `make ping` | Test SSH and sudo access to all nodes |
| `make syntax` | Syntax-check all playbooks |
| `make lint` | Lint the playbooks (needs `ansible-lint`) |
| `make prepare` | Run playbook 00 (hostnames + `/etc/hosts`) |
| `make master` | Run playbook 01 |
| `make join` | Run playbook 02 |
| `make all` | Run 00, 01, then 02 |
| `make hostnames` | Show the hostname and `/etc/hosts` block of every node |
| `make nodes` | `kubectl get nodes -o wide` on the first master |
| `make pods` | `kubectl get pods -A` on the first master |
| `make rancher` | Rancher deployment and pods status |
| `make clean` | Remove retry and log files |

Variables you can override:

```bash
make master INVENTORY=inventory/prod.ini ARGS="-K -v"
```

## Open Rancher

1. Point your Rancher hostname to the first master IP (DNS, or on your laptop):

   ```bash
   echo "10.0.0.10 rancher.example.com" | sudo tee -a /etc/hosts
   ```

2. Open `https://rancher.example.com` and log in as `admin` with the bootstrap password you entered.

Rancher uses a self-signed certificate by default, so the browser will show a warning.

## Use kubectl on a master

kubectl is installed in `/usr/local/bin`, and the playbooks copy the kubeconfig to `~/.kube/config` for the SSH user:

```bash
ssh ubuntu@kube-master-1
kubectl get nodes
```

## Notes

- Run `make prepare` **before** `make master`. RKE2 uses the hostname as the node name, so it must be set first. Changing a hostname after RKE2 is installed breaks the node.
- On cloud-init VMs, playbook 00 adds `preserve_hostname: true` so the name survives a reboot.
- Joining masters are added **one at a time** (`serial: 1`) to keep etcd healthy.
- **Keep the IPs stable.** `/etc/hosts` and the RKE2 join address use the IPs the nodes had when you ran the playbooks. If DHCP gives a node a new IP later, joins and `/etc/hosts` break. Set a DHCP reservation (same IP per MAC address) in your router or hypervisor, or use static IPs.
- Use an **odd number** of masters (1 or 3) so etcd keeps quorum.
- Playbook 01 installs Rancher with `replicas=1`. After joining the other masters, scale it if you want:

  ```bash
  kubectl -n cattle-system scale deploy rancher --replicas=3
  ```

- The Rancher version must be compatible with the Kubernetes version RKE2 installs. See the Rancher support matrix.
- cert-manager is pinned to `v1.15.3` (`cert_manager_version` in playbook 01).
- Both playbooks are safe to run again. RKE2, Helm and kubectl are not reinstalled if present, and Helm uses `upgrade --install`.

## Troubleshooting

| Problem | Check |
|---------|-------|
| Hostname went back after reboot | Check `/etc/cloud/cloud.cfg.d/99-preserve-hostname.cfg` exists, or run `make prepare` again |
| Node does not join | `sudo journalctl -u rke2-server -f` on the joining node |
| Port 9345 unreachable | Firewall or security group between masters |
| Version mismatch on join | Use the same RKE2 version as the first master (`rke2 --version`) |
| Rancher pods not ready | `make rancher` and `kubectl -n cattle-system get pods` |
| `No ssh-agent found` | `eval $(ssh-agent)` then `make ssh-add` |
| `ssh-agent has no key loaded` | `make ssh-add` |
| `Permission denied (publickey)` | Run `make ssh-copy`, and check `ansible_user` in `inventory/hosts.ini` |
| `Inventory still has CHANGE_ME` | Run `make ips` and enter the node IPs |
| `make: ansible not found` | `sudo apt install ansible` |
