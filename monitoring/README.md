# Мониторинг учебной ВМ

Пять контейнеров Compose запускаются только на выделенном Linux-стенде с Docker. cAdvisor требует привилегий и читает файловую систему хоста. Порты сервисов доступны через loopback. Нагрузочный контейнер работает без сети.

Скопируйте каталог в ~/monitoring на ВМ. Из этого каталога выполните

```bash
sudo docker compose config -q
sudo docker compose run --rm --no-deps --entrypoint /bin/promtool prometheus check config /etc/prometheus/prometheus.yml
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:9090/-/ready
```

Откройте туннель с управляющей машины

```bash
ssh -i ~/.ssh/devops_vm -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:9090:127.0.0.1:9090 -L 127.0.0.1:3000:127.0.0.1:3000 devops@192.168.56.101
```

В Grafana на http://127.0.0.1:3000 смените начальный пароль, импортируйте dashboard.json. Источник prometheus-lab подключён автоматически. В Prometheus на http://127.0.0.1:9090/targets проверьте три цели. Дождитесь минутного окна для rate. После проверки завершите туннель и выполните `sudo docker compose down` без флага удаления томов.

[Эксперимент на Linux runner](https://github.com/karim-dz07/devops-gitops/actions/runs/49783971352) включает двухминутную нагрузку, остановку и восстановление Node Exporter, повторное создание контейнеров и проверку истории.
