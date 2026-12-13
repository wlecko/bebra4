# ДЗ-4: облака

- **ФИО:** Смирнов Александр Анатольевич
- **Ожидаемая оценка:** 8 баллов
- **Terraform-бонусы:** +1 за уровень 6, +1 за уровень 8
- **Код:** папка `terraform/`, команды запуска и удаления в `README.md`

## Схема

```mermaid
flowchart TD
    I["Интернет"] -->|"HTTP :80"| LB["Application Load Balancer"]
    subgraph N["Сеть hw4-net, подсеть 10.10.0.0/24"]
        LB -->|":8080, health check /health"| V1["vm-1, без публичного IP"]
        LB -->|":8080, health check /health"| V2["vm-2, без публичного IP"]
        B["hw4-bastion, публичный IP"] -->|"только SSH :22"| V1
        B -->|"только SSH :22"| V2
    end
    I -->|"SSH :22, вход по ключу"| B
```

SSH на `hw4-bastion` открыт с любого адреса: подключение шло из Yandex Cloud Shell, и с правилом на один IP оно не проходило. На доступ к приложению это не влияет.

Время в логах указано в UTC (Москва: UTC+3).

## 4 балла: консоль

![Консоль](evidence/console.png)

## 6 баллов: сеть и ВМ

| Параметр | Значение |
| --- | --- |
| Диапазон подсети | 10.10.0.0/24 |
| Внутренний IP hw4-bastion | 10.10.0.22 |
| Внешний IP hw4-bastion | 51.250.78.250 |

![Сеть](evidence/network.png)
![Подсеть](evidence/subnet.png)
![ВМ с привязкой к подсети](evidence/vm.png)

Подключение по SSH и вывод `hostname`, `ip -brief address`:

```text
===== [2026-12-13 19:56:30 +0000] Уровень 6: SSH на ВМ, hostname и ip -brief address =====
Warning: Permanently added '51.250.78.250' (ED25519) to the list of known hosts.
$ hostname
hw4-bastion
$ ip -brief address
lo               UNKNOWN        127.0.0.1/8 ::1/128 
eth0             UP             10.10.0.22/24 metric 100 fe80::d20d:deff:fe36:152c/64 
```

## 8 баллов: ВМ за балансировщиком

На `vm-1` и `vm-2` работает `server.py` из материалов курса (systemd-сервис `web`, порт 8080).

### Настройки доступа

| Группа | Входящие правила |
| --- | --- |
| hw4-sg-alb | TCP 80 отовсюду; TCP 30080 от проверок балансировщика |
| hw4-sg-backend | TCP 8080 только от hw4-sg-alb; TCP 22 только от hw4-sg-bastion |
| hw4-sg-bastion | TCP 22 с любого адреса, вход только по SSH-ключу |

![ВМ без публичных IP](evidence/vms.png)
![Правила hw4-sg-backend](evidence/sg_backend.png)
![Балансировщик](evidence/alb.png)
![Health checks: обе цели HEALTHY](evidence/healthchecks.png)

### Проверка 1: отвечают обе ВМ

```text
===== [2026-12-13 19:56:35 +0000] Проверка 1: запросы на балансировщик 51.250.84.108 =====
19:56:35  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
19:56:35  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:56:35  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
19:56:35  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:56:35  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
19:56:35  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:56:36  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:56:36  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
19:56:36  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
19:56:36  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
```

### Проверка 2: после остановки сервиса на vm-1 отвечает только vm-2

```text
===== [2026-12-13 19:56:51 +0000] Проверка 2: останавливаем сервис на vm-1 =====
web on vm-1: inactive
Ждём 30 секунд, чтобы сработали health checks

===== [2026-12-13 19:57:21 +0000] Запросы после остановки vm-1 (все должны быть от vm-2) =====
19:57:21  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:22  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200

===== [2026-12-13 19:57:23 +0000] Возвращаем сервис на vm-1 =====
web on vm-1: active
19:57:43  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:44  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
19:57:44  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
19:57:44  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:44  {"message": "Hello from vm-2", "hostname": "vm-2"}  HTTP 200
19:57:44  {"message": "Hello from vm-1", "hostname": "vm-1"}  HTTP 200
```

### Проверка 3: прямой доступ закрыт

Сервис на ВМ работает, но запрос на порт 8080 из `hw4-bastion` той же сети не проходит.

```text
===== [2026-12-13 19:56:36 +0000] Проверка 3: прямой доступ закрыт (сервисы при этом работают) =====
--- сервис на самой ВМ 10.10.0.19
Warning: Permanently added '10.10.0.19' (ED25519) to the list of known hosts.
vm-1
active
{"status": "ok", "hostname": "vm-1"}
--- из hw4-bastion на 10.10.0.19:8080 (ожидается timeout)
curl: (28) Connection timed out after 5002 milliseconds
curl exit code: 28
--- сервис на самой ВМ 10.10.0.6
Warning: Permanently added '10.10.0.6' (ED25519) to the list of known hosts.
vm-2
active
{"status": "ok", "hostname": "vm-2"}
--- из hw4-bastion на 10.10.0.6:8080 (ожидается timeout)
curl: (28) Connection timed out after 5002 milliseconds
curl exit code: 28
```
