#!/bin/bash
# Horde & Hearth: install on every PC in Curtis's cluster WITHOUT ssh.
# Run this on the MSI (the cluster master, where kubectl works):
#   bash install-everywhere.sh
# It uses "kubectl debug node/..." to run the install as each PC's own user.
# The HP (curtis@192.168.12.22) also gets the 24/7 server.
set -u
REL=https://github.com/Proximo0/MagicSmash/releases/download/hh-friends
DOMAIN=hordeandhearth.duckdns.org
SERVER_IP=k8s-worker2      # the HP Envy (192.168.12.22)

node_of() { # a node name, or an IP (LAN or Tailscale)
  if kubectl get node "$1" >/dev/null 2>&1; then echo "$1"; return; fi
  kubectl get nodes -o wide --no-headers | awk -v ip="$1" '$6==ip {print $1}'; }

on_node() { # $1 node ip, $2 command run as root on that PC
  local n; n=$(node_of "$1")
  if [ -z "$n" ]; then echo "!! no cluster node with IP $1"; return 1; fi
  echo "== $1 ($n)"
  kubectl debug "node/$n" -q -it --image=ubuntu --profile=sysadmin -- chroot /host bash -c "$2"
}

pc_install() { # $1 ip, $2 user
  on_node "$1" "su - $2 -c 'curl -fsSL $REL/install_pc.sh | bash'"
}

ONLY="${1:-all}"   # "pcs" = game only, skip the server

# 1. The game on this MSI (proximo)
echo "== this MSI (proximo)"
curl -fsSL "$REL/install_pc.sh" | bash

# 2. The game on the three workers
pc_install k8s-worker1 athena    # Ryzen
pc_install k8s-worker2 curtis    # HP Envy
pc_install k8s-worker3 heather   # Celeron

[ "$ONLY" = pcs ] || {
# 3. The 24/7 server on the HP (asks once for the DuckDNS token, prints the FIRST INVITE CODE)
on_node "$SERVER_IP" "curl -fsSL $REL/install_server.sh -o /tmp/hh-install.sh && bash /tmp/hh-install.sh --domain=$DOMAIN && /opt/realm/kit/status.sh"
}

# 4. Tidy up the helper pods kubectl debug left behind
kubectl get pods --no-headers -o custom-columns=:metadata.name | grep '^node-debugger-' | xargs -r kubectl delete pod --wait=false
echo "DONE"
