#!/usr/bin/env python3
"""Ask for the IP (or DNS name) of each node and write it into the inventory.

Usage: make ips      (or: python3 scripts/set-ips.py [inventory/hosts.ini])
Press Enter to keep the current value.
"""
import re
import sys

path = sys.argv[1] if len(sys.argv) > 1 else "inventory/hosts.ini"
lines = open(path).read().splitlines()
out, section = [], ""

for line in lines:
    m = re.match(r"^\[(.+)\]\s*$", line)
    if m:
        section = m.group(1)
        out.append(line)
        continue

    is_host = (
        section
        and not section.endswith(":vars")
        and line.strip()
        and not line.lstrip().startswith(("#", ";"))
    )
    if not is_host:
        out.append(line)
        continue

    parts = line.split()
    name, rest = parts[0], parts[1:]
    current = next((p.split("=", 1)[1] for p in rest if p.startswith("ansible_host=")), "")
    rest = [p for p in rest if not p.startswith("ansible_host=")]
    shown = "" if current in ("", "CHANGE_ME") else current
    try:
        value = input(f"IP or DNS name of {name} [{shown or 'not set'}]: ").strip()
    except EOFError:
        value = ""
    value = value or current or "CHANGE_ME"
    out.append(" ".join([name, f"ansible_host={value}"] + rest))

open(path, "w").write("\n".join(out) + "\n")
print(f"\nSaved {path}")
