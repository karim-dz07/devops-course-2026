#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C
PASS=0
FAIL=0
check() {
    if [[ $2 == "$3" ]]; then
        echo "[OK] $1 = $3"
        ((++PASS))
    else
        echo "[FAIL] $1: ожидалось $2, получено ${3:-нет данных}"
        ((++FAIL))
    fi
}
echo "Аудит $(hostname -f)  $(date -Is)"
echo "[1] SSH"
sshd_config=$(sudo sshd -T)
for setting in permitrootlogin:no passwordauthentication:no port:2222 maxauthtries:3; do
    key=${setting%:*}
    check "$key" "${setting#*:}" "$(awk -v key="$key" '$1==key{print $2}' <<<"$sshd_config")"
done
echo "[2] UFW"
policy=$(sudo ufw status verbose)
check "UFW" active "$(awk '/^Status:/{print $2}' <<<"$policy")"
check "incoming" deny "$(awk '/^Default:.*\(incoming\)/{print $2}' <<<"$policy")"
echo "[3] Учётные записи"
awk -F: '$3>=1000 && $3<65534 {print $1, $3}' /etc/passwd
echo "[4] Веб-сервер"
check nginx active "$(systemctl is-active nginx)"
sudo nginx -t -q
check "nginx -t" 0 "$?"
openssl x509 -in /etc/ssl/certs/devops.crt -checkend "${MIN_CERT_SECONDS:-2592000}" -noout >/dev/null
check "Срок сертификата" 0 "$?"
unsafe=$(find /var/www/devops-site -perm -o+w -print -quit) || unsafe=error
check "Запись для остальных" "" "$unsafe"
check "Права TLS-ключа" 600 "$(sudo stat -c %a /etc/ssl/private/devops.key)"
echo "Пройдено: $PASS, не пройдено: $FAIL"
[[ $FAIL -eq 0 ]]
