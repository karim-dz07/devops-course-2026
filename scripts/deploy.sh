#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
fail() { echo "$1" >&2; exit 1; }
dry=()
if (( $# )); then
    [[ $# == 1 && $1 == --dry-run ]] || fail "Usage: $0 [--dry-run]"
    dry=(--dry-run)
fi
[[ -f site/index.html ]] || fail "Нет site/index.html"
changes=$(git status --porcelain --untracked-files=all) || fail "Ошибка git status"
[[ -z $changes ]] || fail "Зафиксируйте изменения перед доставкой"
ssh_cmd='ssh -o BatchMode=yes -o ConnectTimeout=5'
if [[ -n ${SSH_CONFIG:-} ]]; then ssh_cmd+=" -F '$SSH_CONFIG'"; fi
rsync -avz --delete --chmod=D755,F644 -e "$ssh_cmd" "${dry[@]}" site/ devops:/var/www/devops-site/ || fail "Сбой rsync"
if (( ${#dry[@]} )); then exit 0; fi
curl -fsS --max-time 10 --cacert "${CA_CERT:-$HOME/devops.crt}" https://devops.local/ -o /dev/null || fail "Проверка HTTPS не пройдена"
echo "Доставлен коммит $(git rev-parse --short HEAD)"
