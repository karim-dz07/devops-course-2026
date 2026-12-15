#!/usr/bin/env bash
# Run on the lab guest only. Keep the original SSH session open during the change.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(hostname -s) == devops-vm && -s /home/devops/.ssh/authorized_keys ]]
case "${1:-}" in
  ssh)
    sudo cp -n /etc/ssh/sshd_config /etc/ssh/sshd_config.backup
    sudo install -m644 config/00-hardening.conf /etc/ssh/sshd_config.d/
    sudo sshd -t
    sudo systemctl disable --now ssh.socket
    sudo systemctl enable --now ssh.service
    sudo systemctl restart ssh
    sudo ss -tlnp | grep sshd ;;
  firewall)
    sudo ufw default deny incoming
    sudo ufw default allow outgoing
    sudo ufw allow 2222/tcp
    sudo ufw allow 80/tcp
    sudo ufw allow 443/tcp
    sudo ufw --force enable
    sudo ufw delete allow 2222/tcp
    sudo ufw limit 2222/tcp comment 'SSH rate-limited'
    sudo ufw logging medium
    sudo hostnamectl set-hostname devops-vm
    sudo sed -i '/^127\.0\.1\.1[[:space:]]/d' /etc/hosts
    echo '127.0.1.1 devops-vm.devops.local devops-vm' | sudo tee -a /etc/hosts ;;
  *) echo "Usage: $0 ssh|firewall" >&2; exit 1 ;;
esac
