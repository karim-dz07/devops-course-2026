# Конфигурация devops-vm

## 1. Машина
Ubuntu Server 24.04 amd64, KVM/libvirt, 2 vCPU, 2048 МиБ, qcow2 25 ГиБ. Начальное состояние — снимок 01-clean-install. Откат стирает последующие изменения в активном диске.

## 2. Сеть
enp1s0 — DHCP через NAT default (192.168.122.174 при установке). enp2s0 — изолированный мост devops-hostonly, адрес 192.168.56.101/24, хост 192.168.56.1. Проверьте `ip -br a`. Локальное сопоставление для клиента — `192.168.56.101 devops.local api.devops.local`. Для отдельной сессии использован файл hosts через libnss_wrapper.

## 3. Доступ
Используется прямое соединение Host-only, проброс не требуется. При NAT без второго интерфейса аналог — 127.0.0.1:2222 → гостевой TCP 22, после усиления → 2222. Псевдоним devops указывает на 192.168.56.101, User devops, Port 2222, IdentityFile ~/.ssh/devops_vm, IdentitiesOnly yes.

## 4. Учётные записи и восстановление
После 01 войдите по выделенному ключу student (sudo) на 22. Проверьте отпечаток ключа узла в консоли. Создайте devops и передайте только публичный ключ. На изолированном стенде автоматизация использует sudo без пароля.

```bash
sudo adduser --disabled-password --gecos '' devops
sudo usermod -aG sudo devops
sudo install -d -o devops -g devops -m700 /home/devops/.ssh
# Сначала доставьте devops_vm.pub в домашний каталог student
sudo install -o devops -g devops -m600 ~/devops_vm.pub /home/devops/.ssh/authorized_keys
echo 'devops ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/devops
sudo chmod 440 /etc/sudoers.d/devops
sudo visudo -cf /etc/sudoers.d/devops
```

## 5. SSH
Скопируйте config/ и scripts/ в ~/devops-course-2026/ пользователя devops. Проверьте вход по ключу на 22. Из этой сессии запустите `scripts/secure-vm.sh ssh`. Файл config/00-hardening.conf устанавливается в /etc/ssh/sshd_config.d/ раньше 50-cloud-init.conf. Порт 2222, только devops по ключу, root, пароль, пустые пароли и X11 отключены. MaxAuthTries 3, LoginGraceTime 30, ClientAliveInterval 300 и ClientAliveCountMax 2. До выхода проверьте новую сессию и `sudo ss -ltnp`. При сохранении старого слушателя перезагрузите гостя после проверки конфигурации.

## 6. UFW
Из новой сессии на 2222 выполните `scripts/secure-vm.sh firewall`. Входящие deny, исходящие allow, TCP 80/443 allow, 2222 limit, журнал medium. Проверьте `sudo ufw status verbose` и `hostname -f` (devops-vm.devops.local). Сценарий аудита запускается на госте из ~/devops-course-2026.

## 7. Снимки
01-clean-install — обновлённая ОС. 02-keys-configured — devops по ключу. 03-ssh-hardened — порт изменён, UFW ещё не включён. Список — `virsh -c qemu:///system snapshot-list devops-vm`.

## 8. Веб-сервер
На VM установите nginx и rsync. Команды для первого развёртывания из корня копии проекта на VM приведены ниже. Приватный ключ читает master-процесс nginx. Срок действия сертификата 365 дней.

```bash
sudo apt install -y nginx rsync
sudo install -d -o devops -g devops -m755 /var/www/devops-site
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout /etc/ssl/private/devops.key -out /etc/ssl/certs/devops.crt -subj /CN=devops.local -addext subjectAltName=DNS:devops.local
sudo chmod 600 /etc/ssl/private/devops.key
sudo chmod 644 /etc/ssl/certs/devops.crt
sudo install -m644 config/devops-site /etc/nginx/sites-available/devops-site
sudo ln -sfn /etc/nginx/sites-available/devops-site /etc/nginx/sites-enabled/devops-site
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
```

С хоста выполните `scp devops:/etc/ssl/certs/devops.crt ~/devops.crt`, затем `scripts/deploy.sh --dry-run` и `scripts/deploy.sh`. Переменные CA_CERT и SSH_CONFIG позволяют указать другие пути. rsync задаёт 755 каталогам и 644 файлам. HTTP перенаправляется на HTTPS. Журналы находятся в /var/log/nginx/devops-site.{access,error}.log. Снимок 04-nginx-https сохраняет конфигурацию TLS до доставки.

## 9. Контейнеризация
На Ubuntu 24.04 amd64 установлены Docker Engine 29.10.2 и Compose 5.8.1. Используется официальный APT-репозиторий Docker.

```bash
sudo install -d -m755 /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod 644 /etc/apt/keyrings/docker.asc
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu noble stable" | sudo tee /etc/apt/sources.list.d/docker.list
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker devops
```

Переподключитесь, чтобы группа docker появилась в id. С хоста выполните `rsync -avz --delete --exclude=.env app/ devops:app/` сначала с --dry-run. На VM выполните следующие команды.

```bash
cd ~/app
(umask 077; test -f .env || sed "s/change_me/$(openssl rand -hex 16)/" .env.example >.env)
chmod 600 .env
docker compose up -d --build
docker compose ps
curl -f http://127.0.0.1:5000/health
```

Том app_db_data хранит PostgreSQL. Хост БД внутри сети app_backend — db, порт 5432 не опубликован. Снимок 05-docker-compose сохраняет оба сервиса. Обновите config/devops-site по разделу 8. location /app/ передаёт запрос на http://127.0.0.1:5000/ со снятием префикса, а корень остаётся статическим. Проверьте /app/health с --cacert.

## 9.1. КР №2
Снимок 06-before-kr2 сделан после проверки прокси и сохранения ufw status numbered. Приложение из ветки kr2/variant-1 репозитория devops-kr2 установлено в ~/kr2 по инструкции README этой ветки. API доступен по https://api.devops.local, внутренний адрес 127.0.0.1:8001. Снимок 07-kr2 сохраняет рабочий стенд. CHECK_KR2=1 включает проверки даже при отсутствии каталога проекта.

## 10. Ansible

ПР №11 опирается на снимок 01-clean-install. Состояние №5–8 доступно в 07-kr2. Управляющий узел — Linux, Python и Ansible Core 2.18.6. Управляемый — Ubuntu Server 24.04 amd64 192.168.56.101. Команды запускаются из ansible/ после проверки отпечатка и записи ключа VM в known_hosts. Ключ devops_vm хранится только на управляющем узле.

```bash
ansible-galaxy collection install -r requirements.yml
ansible-inventory --graph
ansible-playbook -i inventory/bootstrap.ini site.yml --syntax-check
ansible-playbook -i inventory/bootstrap.ini --private-key "$STUDENT_KEY" site.yml
ansible all -m ping
ansible-playbook site.yml
ansible-playbook verify.yml
curl --fail http://192.168.56.101/health
```

STUDENT_KEY указывает на локальный файл ключа student, чей публичный ключ добавлен при создании VM. Вариант с паролем вместо --private-key использует --ask-pass --ask-become-pass. Bootstrap подключается как student на TCP 22. По умолчанию prod.ini выбирает devops на 22 с ключом ~/.ssh/devops_vm и sudo без пароля.

Роль base проверяет ОС, подключает репозиторий Docker и устанавливает службы. ssh создаёт пользователя, добавляет открытый ключ, настраивает sudo, SSH и UFW (22, 80). nginx публикует HTTP на 80. app получает ghcr.io/karim-dz07/devops-ci-app:df196e534df79bf0b5af82f0997db137cdbb506d и проверяет JSON на http://127.0.0.1:5000/health. Это зафиксированная версия ПР №10. Для другой версии передайте -e app_tag=ПОЛНЫЙ_SHA. После КР №3 запуск без переопределения вернёт зафиксированную версию.

verify.yml читает конфигурацию SSH, состояние контейнера, адрес привязки и ответ приложения. Повторный запуск site.yml на исправной VM не меняет ресурсы. При 502 проверьте доступность backend и шаблон, затем повторите site.yml. При неизвестном теге верните проверенный SHA.
