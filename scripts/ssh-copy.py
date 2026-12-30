#!/usr/bin/env python3
"""Copy your SSH public key (from ssh-agent) to every node in the inventory.

Usage: make ssh-copy          (asks for each node's SSH password once)
       python3 scripts/ssh-copy.py [inventory/hosts.ini] [--dry-run]
"""
import json
import subprocess
import sys

args = [a for a in sys.argv[1:] if not a.startswith("--")]
dry = "--dry-run" in sys.argv
inventory = args[0] if args else "inventory/hosts.ini"

data = json.loads(
    subprocess.check_output(["ansible-inventory", "-i", inventory, "--list"], text=True)
)
hosts = data["_meta"]["hostvars"]
failed = []

for name, v in hosts.items():
    target = v.get("ansible_host", name)
    if target == "CHANGE_ME":
        sys.exit("Inventory still has CHANGE_ME. Run: make ips")
    user = v.get("ansible_user")
    dest = f"{user}@{target}" if user else target
    cmd = ["ssh-copy-id", "-o", "StrictHostKeyChecking=accept-new", dest]
    print(f"==> {name}: {' '.join(cmd)}")
    if dry:
        continue
    if subprocess.call(cmd) != 0:
        failed.append(name)

if failed:
    sys.exit(f"\nFailed for: {', '.join(failed)}")
print("\nDone. Test with: make ping")
