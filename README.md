# Дипломная работа по профессии «Системный администратор».Группа SYS-58.Сергеева Людмила.

# Отказоустойчивая инфраструктура в Yandex Cloud

## Оглавление

- [1. Задача](#1-задача)
- [2. Инфраструктура (Terraform)](#2-инфраструктура-terraform)
- [3. Сайт (Ansible)](#3-сайт-ansible)
- [4. Мониторинг (Ansible + Zabbix)](#4-мониторинг-ansible--zabbix)
- [5. Логи (Docker + Ansible: Elasticsearch, Kibana, Filebeat)](#5-логи-docker--ansible-elasticsearch-kibana-filebeat)
- [6. Сеть (Yandex Cloud VPC + Terraform)](#6-сеть-yandex-cloud-vpc--terraform)
- [7. Резервное копирование (Terraform + Yandex Cloud)](#7-резервное-копирование-terraform--yandex-cloud)
- [8. Проверка отказоустойчивости (ALB)](#8-проверка-отказоустойчивости-alb)
- [9. Примечания](#9-примечания)
- [10. Заключение](#10-заключение)
- [11. Использованные файлы по разделам](#11-использованные-файлы-по-разделам)

---

## 1. Задача

**Ключевая задача** — разработать отказоустойчивую инфраструктуру для сайта, включающую мониторинг, сбор логов и резервное копирование основных данных.

Инфраструктура размещается в Yandex Cloud и отвечает минимальным стандартам безопасности: токен облака не выкладывается в git.

**Состав решения:**
- 2 веб-сервера nginx в разных зонах, за Application Load Balancer;
- Zabbix (frontend + server + PostgreSQL) — мониторинг по принципу USE;
- Elasticsearch + Kibana + Filebeat — сбор логов nginx;
- Bastion host — единственная точка SSH-доступа;
- NAT-шлюз для исходящего трафика приватных ВМ;
- Ежедневные снапшоты всех дисков со сроком хранения 7 дней.

![alt text](<Screenshots/01-Task/Task 1-1.png>)

![alt text](<Screenshots/01-Task/Task 1-2.png>)

---


## 2. Инфраструктура (Terraform)

Вся инфраструктура проекта описана кодом Terraform и разворачивается в Yandex Cloud одной командой terraform apply — без ручных действий в консоли. Конфигурация включает сеть с разделением на публичные и приватные подсети, семь виртуальных машин по ролям, группы безопасности, балансировщик ALB с TLS-терминированием, DNS-зону и сервисный аккаунт. Ручные операции в консоли выполняются только там, где Terraform это не покрывает: регистрация домена у регистратора и получение сертификата на Reg.ru. Импорт сертификата в Certificate Manager автоматизирован Terraform-ресурсом.

**Шаг 1. Проверка версии Terraform**

Убедимся, что Terraform установлен и работает. Вывод команды покажет версию и напомнит, куда указывает исполняемый файл:

```bash
terraform version
```
![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-1.png>)

### 2.1 Развёртывание инфраструктуры с помощью Terraform:

**Шаг 1. Проверка и приведение к единому стилю кода**
```bash
terraform fmt -check -recursive
```
*Что делает команда:*
- проверяет, соблюдён ли единый стиль форматирования Terraform-файлов (отступы, переносы, пробелы);
- флаг -check не меняет файлы, а только сообщает, есть ли отклонения;
- если вывод пустой — код уже в правильном стиле;
- если есть строки с +/- — нужно запустить terraform fmt без -check, чтобы автоматически поправить;
- показывает, что код поддерживается в читаемом виде и соответствует стандартам IaC.

**Шаг 2. Инициализация проекта и загрузка провайдеров**
```bash
terraform init
```
*Что делает команда:*
- скачивает провайдер yandex-cloud/yandex (или берёт из локального кэша);
- настраивает бэкенд;
- создаёт папку .terraform и lock-файл terraform.lock.hcl;
- это обязательный первый шаг перед любым применением конфигурации.

**Шаг 3. Проверка синтаксиса и согласованности конфигурации**
```bash
terraform validate
```
*Что делает команда:*
- проверяет синтаксис всех .tf-файлов, типы переменных, корректность ссылок на ресурсы и data-источники;
- не трогает облако и не смотрит на реальное состояние инфраструктуры;
- подтверждает, что конфигурация логически верна и готова к планированию. Если тут ошибка — plan и apply делать бессмысленно.

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-2.png>)

*Шаги 1–3 — Проверка стиля кода, инициализация и валидация конфигурации*

**Шаг 4. Создание плана изменений (без применения)**
```bash
terraform plan -out plan.tfplan
```
*Что делает команда:*
- сравнивает текущую конфигурацию с реальным состоянием (state) и строит план действий: какие ресурсы будут созданы, изменены или удалены. Результат сохраняется в бинарный файл plan.tfplan;
- критически важно, что план сохраняется в файл. Это гарантирует, что между просмотром и применением не произойдёт рассинхронизации.

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-3.png>)

**Шаг 5. Применение плана (развёртывание инфраструктуры)**
```bash
terraform apply "plan.tfplan"
```
*Что делает команда:*
- применяет именно тот план, который был сохранён в plan.tfplan;
- Terraform спросит подтверждение (Enter yes to accept...) — это защита от случайных изменений;
- после подтверждения создаются/обновляются ресурсы в Yandex Cloud;
- финальный шаг развёртывания. Фиксируют итоговую сводку: сколько ресурсов добавлено/изменено/уничтожено, а также вывод outputs (IP-адреса, которые пойдут в Ansible и DNS).

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-4.png>)

**Шаг 6. Экспорт идентификаторов и сетевых адресов**

Outputs объявлены в `outputs.tf` и формируются после применения плана — до первого `terraform apply` их не существует.

```bash
terraform output > outputs.txt
cat outputs.txt
```
*Что делают команды:*
- первая команда выгружает значения outputs в текстовый файл outputs.txt;
- вторая показывает его содержимое;
- outputs — связующее звено между Terraform и Ansible: публичный IP бастиона идёт в inventory/hosts.ini (ansible_host и ProxyJump), остальные адреса — в README и для проверок;
- это контрольная точка: инфраструктура поднялась с нужными адресами.

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-5.png>)

**Шаг 7. Проверка публичных адресов в Terraform state**

Outputs — это значения для связи с другими инструментами. Последний контроль той же идеи — убедиться, что и внешняя адресация инфраструктуры целиком описана кодом. Проверяем state:

```bash
terraform state list | grep vpc_address
```
*Что делает команда:*
- выводит из Terraform state все ресурсы публичных адресов проекта;
- ожидаемый результат: четыре ресурса — alb_public_ip (балансировщик), bastion_public_ip (бастион), kibana_public_ip (Kibana), zabbix_public_ip (Zabbix);
- подтверждает, что публичные IP не выданы вручную в консоли, а созданы Terraform-ресурсами yandex_vpc_address: при пересоздании инфраструктуры через terraform apply адреса будут выданы снова тем же кодом;
- дополнительная гарантия воспроизводимости: и машины, и внешние точки входа восстанавливаются из одного репозитория, без ручных действий.

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-6.png>)

### 2.2 Созданная инфраструктура

После `terraform apply` в облаке развёрнута полная инфраструктура. Состав и состояние всех 7 ВМ показаны ниже: сначала распределение по подсетям и ролям, затем — что установлено на каждой машине.

**Compute Cloud — 7 ВМ:**

| ВМ | Подсеть | Назначение |
|---|---|---|
| bastion-vm | публичная (public-subnet) | jump host, порт 22 |
| kibana-vm | публичная (public-subnet) | визуализация логов (доступ только через SSH-туннель с бастиона) |
| zabbix-frontend-vm | публичная (public-subnet) | веб-интерфейс Zabbix |
| web-nginx1-vm | приватная (private-subnet-a) | веб-сервер |
| web-nginx2-vm | приватная (private-subnet-d) | веб-сервер (другая зона) |
| zabbix-server-vm | приватная (private-subnet-a) | сервер мониторинга |
| elk-vm | приватная (private-subnet-d) | Elasticsearch |

**Распределение по ВМ (что установлено на каждой машине):**

| ВМ | IP (внешний / внутренний) | Что установлено |
|---|---|---|
| bastion-vm | 89.169.134.170 / 192.168.0.20 | чистый SSH-шлюз, порт 22 |
| web-nginx1-vm | — / 192.168.10.31 | nginx, stub_status, Filebeat, Zabbix Agent 2 |
| web-nginx2-vm | — / 192.168.20.32 | nginx, stub_status, Filebeat, Zabbix Agent 2, data-диск 10 ГБ (/data) |
| zabbix-server-vm | — / 192.168.10.50 | Zabbix Server, PostgreSQL, Zabbix Agent 2 |
| zabbix-frontend-vm | 89.169.136.230 / 192.168.0.30 | nginx + php-fpm (UI Zabbix), Zabbix Agent 2 |
| elk-vm | — / 192.168.20.40 | Docker → Elasticsearch, Zabbix Agent 2 |
| kibana-vm | 51.250.65.141 / 192.168.0.40 | Docker → Kibana, Zabbix Agent 2 |

Внешних IP у веб-серверов нет намеренно: из интернета они недоступны напрямую, весь пользовательский трафик проходит только через балансировщик. Доступ к ним по SSH — через бастион.

**Прочие ресурсы:**
- Virtual Private Cloud — 1: `network-monitoring`;
- Подсети — 4: `public-subnet`, `private-subnet-a`, `public-subnet-d`, `private-subnet-d`;
- Identity and Access Management — 1: сервисный аккаунт `terraform-sa`;
- Application Load Balancer — 1: `web-alb` (публичный IP 84.201.172.37);
- HTTP-роутер — 1: `web-router`;
- Группа бэкендов — 1: `web-backend-group`;
- Группы безопасности — 7: `sg-kibana`, `sg-bastion`, `sg-zabbix-frontend`, `sg-web`, `sg-elk`, `sg-zabbix-server`, `sg-alb`;
- Cloud DNS — 1: публичная DNS-зона домена `isp-vm.ru`;
- Certificate Manager — 1: `web-cert` — импортированный TLS-сертификат для ALB.

*Каждый тип ресурсов подтверждён скриншотом консоли:*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-7.png>)

*Одна сеть. Четыре подсети: публичные — bastion, Zabbix-frontend, Kibana и ALB; приватные — веб-серверы, Zabbix Server и ELK*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-8.png>)

*Семь Security Groups — по одной на роль каждого сервиса; правила подробно разобраны в разделе 6*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-9.png>)

*Публичная DNS-зона site-zone для домена isp-vm.ru, созданная Terraform-ресурсом yandex_dns_dnszone*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-10.png>)

*Application Load Balancer со статусом Active и публичным IP 84.201.172.37 — единственная внешняя точка входа на сайт*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-11.png>)

*Карта балансировки web-alb: два листенера (HTTPS 443 и HTTP 80) через HTTP-роутер направляют трафик в группу бэкендов web-backend-group с целевой группой web-target-group*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-12.png>)

*Импортированный self-managed сертификат в статусе «Издан» — подключён к HTTPS-listener ALB*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-13.png>)

*Сервисный аккаунт terraform-sa, под которым Terraform создаёт все ресурсы проекта*

### 2.3 DNS и делегирование

**Шаг 1. Проверка делегирования домена**
```bash
dig isp-vm.ru NS +short
```
*Что делает команда:*
- команда запрашивает у DNS-серверов список авторитетных серверов (NS-записи) для домена isp-vm.ru;
- флаг +short убирает лишнюю служебную информацию и оставляет только имена серверов;
- эта команда подтверждает, что домен делегирован на DNS-инфраструктуру Yandex Cloud. Результат (ns1.yandexcloud.net, ns2.yandexcloud.net) доказывает, что публичная DNS-зона создана корректно и готова обслуживать запросы. Это важный этап: без делегирования никакие A-записи не будут работать для внешнего мира.

**Шаг 2. Проверка A-записи корневого домена**
```bash
dig isp-vm.ru A +short
```
*Что делает команда:*
- запрашивает A-запись (IPv4-адрес) для корневого домена isp-vm.ru и выводит только IP-адрес;
- показывает, что Terraform-ресурс yandex_dns_recordset успешно создал A-запись и она указывает на публичный IP Application Load Balancer (ALB). Это прямое доказательство, что трафик по домену будет попадать на балансировщик, а не теряться;
- используется как подтверждение работоспособности инфраструктуры.

**Шаг 3. Проверка A-записи поддомена www**
```bash
dig www.isp-vm.ru A +short
```
*Что делает команда:*
- аналогично предыдущей, но запрашивает A-запись для поддомена www.isp-vm.ru;
- доказывает, что в DNS-зоне настроены обе записи — и для корня, и для www. Это важно для отказоустойчивости и удобства пользователей: сайт доступен по обоим адресам.

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-14.png>)

*Шаги 1–3 — делегирование домена на ns1/ns2.yandexcloud.net, A-записи корня и www возвращают 84.201.172.37 — адрес балансировщика*

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-15.png>)

*Записи зоны: A-записи корня isp-vm.ru. и www.isp-vm.ru. указывают на 84.201.172.37 (публичный IP ALB); NS-запись делегирует домен на ns1/ns2.yandexcloud.net*

### 2.4 Сертификат

Сайт доступен по HTTPS: для домена `isp-vm.ru` используется TLS-сертификат, полученный вместе с доменом на Reg.ru. Балансировщик настроен на работу по HTTPS, при этом на бэкенды трафик идёт по HTTP — терминирование TLS происходит на ALB.

**Исходные файлы** (каталог `keys/`, в git не попадают):

| Файл | Назначение |
|---|---|
| `domain.pem` | сертификат домена (leaf) |
| `chain.pem` | цепочка промежуточных сертификатов CA |
| `fullchain.pem` | сертификат + цепочка (загружается в Certificate Manager) |
| `privkey.pem` | приватный ключ сертификата |

**Шаг 1. Импорт сертификата в Certificate Manager (Terraform-ресурс)**

Сертификат импортирован как self-managed — тело и приватный ключ читаются из локальных файлов через переменные (`alb.tf`):

```hcl
resource "yandex_cm_certificate" "web-cert" {
  name        = "web-cert"
  description = "Импортированный TLS-сертификат для ALB"

  self_managed {
    certificate = file(var.cert_fullchain)
    private_key = file(var.cert_privkey)
  }
}
```

*Что делает ресурс:*
- `file(var.cert_fullchain)` — читает файл `fullchain.pem` (сертификат + цепочка CA) и передаёт его в Certificate Manager как тело сертификата;
- `file(var.cert_privkey)` — читает приватный ключ `privkey.pem`; без него импорт невозможен;
- блок `self_managed` означает, что сертификат не выпускается Yandex Cloud, а импортируется уже готовый — так с приватным ключом из Reg.ru;
- после применения ресурс получает ID, по которому сертификат подключается к listener балансировщика;
- файлы сертификата лежат в `keys/` и не коммитятся в git.

**Шаг 2. Привязка сертификата к балансировщику**

У ALB настроены два listener (`alb.tf`). Основной — HTTPS на порту 443: TLS терминируется на балансировщике, сертификат подключён через `certificate_ids`, а внутри обработчика `http_handler` трафик уходит на роутер и дальше на HTTP-бэкенды:

```hcl
listener {
  name = "https-listener"
  endpoint {
    address {
      external_ipv4_address {}
    }
    ports = [443]
  }
  tls {
    default_handler {
      certificate_ids = [yandex_cm_certificate.web-cert.id]
      http_handler {
        http_router_id = yandex_alb_http_router.web-router.id
      }
    }
  }
}
```

*Что делает блок:*
- `protocol = tls`, порт 443 — listener принимает HTTPS-соединения от пользователей;
- `certificate_ids = [yandex_cm_certificate.web-cert.id]` — привязка импортированного сертификата: балансировщик предъявляет его клиентам при TLS-рукопожатии;
- `http_handler { http_router_id = ... }` — после расшифровки трафик уходит на HTTP-роутер и дальше на бэкенды по обычному HTTP;
- терминирование TLS на ALB означает: шифрование есть только на участке «пользователь → балансировщик», а веб-серверы получают нешифрованный HTTP — их трогать не нужно.

Второй listener — HTTP на порту 80 — оставлен как прямой вход на роутер без шифрования: сайт одновременно отвечает и по `http://`, и по `https://`.

**Вывод раздела 2:**
Инфраструктура полностью описана Terraform-кодом и развёрнута за один прогон: семь ВМ в двух зонах доступности, сеть с публичными и приватными подсетями, семь групп безопасности по ролям сервисов, балансировщик ALB с HTTPS- и HTTP-listener и импортированным TLS-сертификатом, DNS-зона с A-записями на публичный IP балансировщика. Корректность каждого шага подтверждена: код отформатирован (terraform fmt), конфигурация валидна (terraform validate), план применён из файла без рассинхронизации, outputs выгружены в файл для Ansible, публичная адресация подтверждена в state. Сайт отвечает по домену isp-vm.ru на адресе 84.201.172.37 — балансировщик является единственной внешней точкой входа для веб-трафика; веб-серверы и серверная часть сервисов мониторинга (zabbix-server, Elasticsearch) размещены в приватных подсетях, а их веб-интерфейсы (zabbix-frontend, Kibana) — в публичной подсети с ограничением доступа группами безопасности. Инфраструктура воспроизводима: из одного репозитория она поднимается заново без ручных действий, что подтверждается Terraform state и консистентностью всех ресурсов.

```mermaid
graph TB
    subgraph EXT[" "]
        INT["🌐 Интернет"]
        ADM["👤 Админ"]
    end

    subgraph PUB["🌐 Публичная подсеть"]
        ALB["⚖️ ALB"]
        BAST["🛡️ Bastion"]
        ZF["📊 Zabbix-frontend"]
        KB["📦 Kibana"]
    end

    subgraph PRIV["🔒 Приватные подсети · зоны a и d"]
        W1["🖥️ web-nginx1"]
        W2["🖥️ web-nginx2"]
        ZS["📊 Zabbix-server<br/>+ PostgreSQL"]
        ELK["📦 Elasticsearch"]
    end

    INT -- "HTTPS 443" --> ALB
    ADM -- "SSH" --> BAST

    ALB -- "HTTP 80" --> W1
    ALB -- "HTTP 80" --> W2

    BAST -. "SSH ко всем ВМ" .-> PRIV

    INT -. "❌ напрямую нельзя" .-> W1
    INT -. "❌ напрямую нельзя" .-> ELK

    classDef internet fill:#FFE6CC,stroke:#D79B00,stroke-width:2px,color:#7A4E00
    classDef alb fill:#DAE8FC,stroke:#6C8EBF,stroke-width:2px,color:#1F4E79
    classDef bast fill:#DAE8FC,stroke:#6C8EBF,stroke-width:2px,color:#1F4E79
    classDef zbxfe fill:#FFF2CC,stroke:#D6B656,stroke-width:2px,color:#6E5510
    classDef kibana fill:#FFE6CC,stroke:#D79B00,stroke-width:2px,color:#7A4E00
    classDef web fill:#D5E8D4,stroke:#82B366,stroke-width:2px,color:#2E5B1E
    classDef zbx fill:#F8CECC,stroke:#B85450,stroke-width:2px,color:#6B2D28
    classDef elk fill:#E1D5E7,stroke:#9673A6,stroke-width:2px,color:#4A2E5C

    class INT internet
    class ADM internet
    class ALB alb
    class BAST bast
    class ZF zbxfe
    class KB kibana
    class W1,W2 web
    class ZS zbx
    class ELK elk

    style EXT fill:#FBE4EC,stroke:#E58FB1,stroke-width:2px
    style PUB fill:#E1D5E7,stroke:#9673A6,stroke-width:2px
    style PRIV fill:#D5F5F5,stroke:#00A3A3,stroke-width:2px
```

![alt text](<Screenshots/02-Infrastructure-Terraform/Инфраструктура - Terraform 2-16.png>)

*Схема сетевого доступа к инфраструктуре*

---


## 3. Сайт (Ansible)

Инфраструктура из раздела 2 развёрнута, но сайт ещё не работает: балансировщик активен, а веб-серверы пусты. Раздел 3 сначала показывает состояние «до», затем разворачивает nginx через Ansible и проверяет результат.

### 3.1 Inventory и проверка доступности

**Шаг 1. Inventory**

Инвентарь `inventory/hosts.ini` описывает все ВМ стенда. Для раздела 3 важны две части: группа `webservers` и настройки подключения:

```ini
[webservers]
web-nginx1-vm.ru-central1.internal zone=ru-central1-a
web-nginx2-vm.ru-central1.internal zone=ru-central1-d

[all:vars]
ansible_user=ubuntu
ansible_python_interpreter=/usr/bin/python3
ansible_ssh_common_args='-o ProxyJump=ubuntu@89.169.134.170'
```
*Что делает файл:*
- веб-серверы адресуются по внутренним FQDN — публичных IP у них нет, управление идёт только внутри приватной сети;
- ProxyJump в [all:vars] — все подключения к приватным ВМ идут через bastion-хост: единственную точку входа в сеть
- полный инвентарь — в репозитории, там же группы под ELK и Zabbix из следующих разделов.

**Шаг 2. Проверка связи по FQDN**
```bash
ansible all -m ping -i inventory/hosts.ini
```
*Что делает команда:*
- модуль ping проверяет доступность всех хостов инвентаря через SSH: аутентификацию, ProxyCommand через бастион, запуск Python на удалённой стороне;
- бастион отвечает напрямую, остальные шесть ВМ — через ProxyJump: у приватных машин нет публичных адресов, путь к ним лежит только через bastion-хост.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-1.png>)

В выводе — SUCCESS по каждому хосту (ping: "pong"): инвентарь на FQDN построен верно, ключ принят, бастион пропускает управление ко всем машинам стенда.

### 3.2 Состояние сайта до деплоя

**Шаг 1. Проверка сайта по HTTPS — ожидаемо падает**
```bash
curl -k -I https://isp-vm.ru
curl -I https://isp-vm.ru
```
*Что делают команды и что видим:*
- обе команды отправляют HEAD-запрос к сайту по HTTPS через балансировщик: первая — с отключенной проверкой сертификата (-k), вторая — с полной;
- обе падают одинаково: curl: (7) Failed to connect to isp-vm.ru port 443 … В соединении отказано;
- отказ возникает на этапе TCP-соединения — до TLS-рукопожатия дело не доходит, поэтому проверка сертификата ничего не меняет: проблема не в сертификате;
- балансировщик активен и слушает порт 443, но обе цели в состоянии UNHEALTHY — на веб-серверах ещё нет nginx, отвечать некому;
- это ожидаемое промежуточное состояние, а не авария: Terraform создал только инфраструктуру, содержимое ВМ — задача этого раздела.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-2.png>)

**Шаг 2. Healthcheck балансировщика подтверждает причину**

Состояние целей проверяется в консоли Yandex Cloud: балансировщик `web-alb` → вкладка «Проверки состояния». Healthcheck настроен как HTTP-запрос к порту 80: пока nginx на веб-серверах не установлен, запрос встречает отказ, и обе цели помечаются как UNHEALTHY.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-3.png>)

### 3.3 Подключение и разметка data-диска на web-nginx2

Облачный диск 10 ГБ для web-nginx2 создаётся Terraform-ресурсом из `disks.tf` (раздел 2), а его разметка и монтирование выполняются плейбуком `data-disk.yml`.

**Шаг 1. Состав задач плейбука**

```bash
ansible-playbook data-disk.yml --list-tasks -i inventory/hosts.ini
```
*Что делает команда:*
- выводит список задач плейбука без их выполнения (флаг `--list-tasks`);
- логика плейбука идемпотентна и безопасна: сначала проверяется наличие устройства /dev/vdb (модуль stat), и только если диск прикреплён — выполняются разметка ФС ext4 и монтирование в /data (условия when в YAML);
- если диск не прикреплён к ВМ, задачи ФС и монтирования пропускаются без ошибок — плейбук не пытается размечать отсутствующее устройство; повторный запуск при смонтированном диске ничего не меняет: модуль filesystem не пересоздаёт уже существующую ФС ext4.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-4.png>)

### 3.4 Развёртывание nginx на веб-серверах

**Шаг 1. Запуск плейбука**
```bash
ansible-playbook nginx.yml -i inventory/hosts.ini
```
*Что делает команда:*
- плейбук устанавливает nginx на обе веб-ВМ;
- копирует идентичные статические файлы сайта и конфигурацию;
- включает и запускает сервис;
- ОС и содержимое ВМ получаются одинаковыми — это веб-серверы;
- показывает автоматизацию установки идентичных веб-серверов через IaC — вручную на каждой ВМ ничего не настраивалось.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-5.png>)

*В выводе:* плейбук отработал по каждой ВМ с failed=0 — одинаковый набор задач выполнен на обеих машинах, включая хендлер reload nginx, который применил новую конфигурацию.Суммы changed у ВМ разные — 12 против 5 — и это не ошибка: Ansible помечает задачу как changed только при фактическом изменении. На web-nginx2 часть задач уже была в целевом состоянии (в кадре видно: «Пользователь zabbix в группе adm» и «отключение дефолтного сайта» вернули ok), поэтому там меньше изменений. Повторный запуск плейбука не ломает настроенное состояние — это и есть идемпотентность Ansible.

### 3.5 Проверка результата

**Шаг 1. Цели балансировщика стали HEALTHY**
Снова открываем вкладку «Проверки состояния» балансировщика `web-alb` — тот же экран, что в разделе 3.2 шаг 2, но теперь обе цели HEALTHY в обеих зонах: healthcheck получает HTTP-ответ от nginx на порту 80, и балансировщик направляет на бэкенды реальный трафик.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-6.png>)

**Шаг 2. Проверка работы сайта снаружи**
```bash
curl -k -I https://isp-vm.ru
```
*Что делает команда и что видим:*
- HEAD-запрос к сайту по HTTPS через балансировщик (-k — curl не проверяет сертификат, достаточно самого соединения);
- в ответ — HTTP/2 200: соединение установлено, TLS на балансировщике слушает порт 443, сайт отвечает;
- в заголовках — server: ycalb: ответ сформирован балансировщиком ALB, а не веб-сервером напрямую — трафик проходит полную цепочку «интернет → ALB → бэкенды»;
- в разделе 3.2 шаг 1: та же команда, что падала с «отказано», теперь отвечает 200.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-7.png>)

```bash
for i in 1 2 3 4; do curl -s https://isp-vm.ru | head -3; done
```
*Что делает команда:*
- запрашивает главную страницу четыре раза подряд, выводя первые три строки каждой страницы;
- одинаковый ответ при каждом запросе — сайт отвечает стабильно, без сбоев и пауз, трафик проходит через ALB на веб-серверы.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-8.png>)

**Шаг 3. Открытие сайта в браузере**

Открываем https://isp-vm.ru в браузере: страница «Дипломный стенд: Terraform + Ansible» загружается полностью — заголовок, навигация, изображения. Рядом с адресной строкой — значок защищённого соединения: браузер проверил сертификат (домен, цепочка доверенных центров, срок действия) и не нашёл нарушений. Это финальная проверка HTTPS-цепочки глазами пользователя, а не инструментом.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-9.png>)

**Шаг 4. Проверка идентичности веб-серверов (контрольные суммы)**
```bash
BASTION=89.169.134.170  # публичный IP бастиона

# хеш главной страницы
ssh -J ubuntu@$BASTION ubuntu@192.168.10.31 "md5sum /var/www/html/index.html"
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 "md5sum /var/www/html/index.html"

# хеши картинок
ssh -J ubuntu@$BASTION ubuntu@192.168.10.31 "md5sum /var/www/html/images/*"
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 "md5sum /var/www/html/images/*"

# хеш конфига nginx
ssh -J ubuntu@$BASTION ubuntu@192.168.10.31 "md5sum /etc/nginx/sites-available/default"
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 "md5sum /etc/nginx/sites-available/default"
```
*Что делают команды:*
- через SSH-jump на бастион на каждой веб-ВМ вычисляются контрольные суммы md5: главной страницы, всех картинок и конфигурации nginx;
- опция -J включает ProxyJump — подключение идёт строго через бастион, напрямую приватные ВМ недоступны;
- доказывает, что содержимое двух ВМ идентично.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-10.png>)

**Шаг 5. Сводная проверка обоих веб-серверов**
```bash
for host in 192.168.10.31 192.168.20.32; do
  echo "===== web-nginx ($host) ====="
  ssh -J ubuntu@$BASTION ubuntu@$host \
    "nginx -v 2>&1; systemctl is-active nginx; md5sum /var/www/html/index.html; curl -s http://localhost | md5sum; curl -sI http://localhost | head -1"
done
```
*Что делает команда:*
- цикл по двум веб-ВМ собирает полную сводку: версию nginx, статус сервиса (active), хеш файла на диске, хеш отдаваемой через localhost страницы и первую строку HTTP-ответа.

![alt text](<Screenshots/03-Site-Nginx/Сайт - Ansible 3-11.png>)

**Вывод раздела 3:**
Ansible настроен и применён к обеим веб-машинам через бастион: nginx развёрнут и запущен, data-диск web-nginx2 размечен и смонтирован в /data. Все плейбуки идемпотентны — повторный запуск не вносит изменений. Конфигурация веб-серверов полностью управляется кодом из каталога `ansible/`.

---


## 4. Мониторинг (Ansible + Zabbix)

Инфраструктура из разделов 2–3 работает, но остаётся «слепой»: о выходе веб-сервера из строя или исчерпании ресурсов можно узнать, только открыв сайт и увидев ошибку. Раздел 4 разворачивает Zabbix — сервер и фронтенд на выделенных ВМ, агенты Zabbix 2 на всех машинах, — настраиваем шаблоны наблюдения и дашборд по методике USE, а в финале на практике проверяем полный цикл инцидента: генерация CPU-нагрузки на web-nginx2 → срабатывание триггера → автоматическое разрешение проблемы после снятия нагрузки.

**Шаг 1. Подготовка: коллекция для PostgreSQL**
```bash
ansible-galaxy collection install community.postgresql
ansible-galaxy collection list | grep -A2 community
```
*Что делают команды:*
- первая команда ставит коллекцию community.postgresql — она содержит модули для работы с PostgreSQL (создание БД, пользователей, прав). Без неё плейбук zabbix-server.yml не сможет поднять базу данных для Zabbix;
- повторный запуск безопасен: galaxy подтверждает «already installed» и ничего не меняет — установка идемпотентна;
- вторая подтверждает установку: ansible-galaxy list выводит коллекции из всех путей, а grep с контекстом оставляет записи community с версиями. Актуальная версия коллекции — 5.1.3 (последняя строка вывода; дубль 1.1.1 — копия в другом пути, задействуется свежая).

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-1.png>)

**Шаг 2. Развёртывание Zabbix Server**
```bash
ansible-playbook zabbix-server.yml -i inventory/hosts.ini
```
*Что делает команда:*
- плейбук настраивает ВМ zabbix-server (192.168.10.50, приватная подсеть);
- устанавливает сервер Zabbix, PostgreSQL как хранилище, настраивает схему БД, запускает сервисы zabbix-server и zabbix-agent2;
- демонстрирует автоматизацию установки центра мониторинга через IaC: вручную на ВМ не выполнялось ни одной команды.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-2.png>)

**Шаг 3. Проверка Zabbix Server и связи с БД**
```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.10.50 \
  "sudo systemctl is-active zabbix-server; sudo grep -c 'cannot connect' /var/log/zabbix/zabbix_server.log || echo 'no db errors'"
```
*Что делает команда и что видим:*
- заходим через бастион на сервер Zabbix и проверяем две вещи: статус сервиса (active) и отсутствие в логе ошибок подключения к базе данных (cannot connect);
- в выводе видна работа связки ||: grep -c насчитал ноль совпадений и вернул код выхода 1 (совпадений нет), поэтому выполнился echo 'no db errors' — вместо голого нуля в выводе появилась ясная строка;
- база данных — самая частая точка сбоя при настройке Zabbix: пакет ставится, сервис стартует, а без готовой базы он вечно перезапускается с ошибкой в логе. У меня этот риск снят плейбуком: порядок создания БД, пользователя и схемы описан в zabbix-server.yml и отработан автоматикой — проверка подтверждает, что связка «сервер + PostgreSQL» собралась корректно.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-3.png>)

**Шаг 4. Развёртывание Zabbix Frontend**
```bash
ansible-playbook zabbix-frontend.yml -i inventory/hosts.ini
```
*Что делает команда и что видим:*
- плейбук настраивает ВМ zabbix-frontend (192.168.0.30, публичная подсеть);
- в кадре читаются задачи плейбука: конфиг сайта Zabbix для nginx, подключение сайта, удаление дефолтной заглушки nginx, конфиг подключения к БД, часовой пояс PHP, запуск php-fpm и nginx — весь стек веб-интерфейса собирается автоматикой;
- frontend указывает на сервер Zabbix в приватной подсети: интерфейс лишь отображает данные, всю работу с метриками делает сервер;
- это реализация разделения компонентов: сервер мониторинга остаётся в закрытом контуре, наружу выставлен только веб-интерфейс — меньше открытой поверхности атаки;
- PLAY RECAP: ok=14 changed=11 failed=0 — все задачи применились без ошибок.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-4.png>)

**Шаг 5. Проверка доступности веб-интерфейса**

Открываем в браузере: http://89.169.136.230 (публичный IP zabbix-frontend).

Авторизация: логин `Admin`, пароль `zabbix` (стандартные учётные данные Zabbix).

*Что проверяем и что видим:*
- форма входа открывается из интернета по публичному IP — nginx + PHP-FPM на frontend работают;
- после логина открывается дашборд — интерфейс соединился с сервером Zabbix в приватной подсети;
- блок «System information» подтверждает связку напрямую: «Zabbix server is running: Yes — 192.168.10.50:10051», версии сервера и frontend совпадают (7.0.32, «Up to date»);
- виджет «Problems by severity» уже показывает Average-проблему «Zabbix agent is not available»: агенты на хостах ещё не развёрнуты — мониторинг честно фиксирует пробел. После шагов 6–7 этот же виджет уйдёт в нули, что и станет доказательством работы агентов.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-5.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-6.png>)

**Шаг 6. Установка Zabbix-агентов на все ВМ**
```bash
ansible-playbook zabbix-agent.yml -i inventory/hosts.ini
ansible linux -m shell -a "systemctl is-active zabbix-agent2" -i inventory/hosts.ini
```
*Что делают команды и что видим:*
- первая — запуск плейбука: он ставит агент второй версии на все машины стенда и настраивает их на отправку метрик на zabbix-server (параметр Server=192.168.10.50);
в кадре читается структура плейбука: установка пакета → формирование конфига zabbix_agent2.conf через template → рестарт сервиса хендлером. Конфиг меняется — сервис перезапускается, промежуточных «холостых» рестартов нет;
PLAY RECAP: failed=0 на всех хостах. У zabbix-server и zabbix-frontend по одной задаче в статусе skipped — задача с условием, неприменимая к этим ролям; на остальных хостах ok=7 changed=5;
- вторая команда проверяет сервис ad-hoc по группе linux: шесть машин отвечают active с кодом возврата 0 — агенты не просто установлены, а работают. Бастион в инвентаре вынесен в отдельную группу, его агент подтверждён кадром плейбука.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-7.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-8.png>)

**Шаг 7. Регистрация хостов в Zabbix**
В веб-интерфейсе Zabbix: Data collection → Hosts → Create host — для каждой ВМ стенда. Итог — семь хостов (в списке «Displaying 7 of 7 found»).

1. Для каждого хоста — Host name — FQDN машины:
- zabbix-server-vm.ru-central1.internal
- zabbix-frontend-vm.ru-central1.internal
- web-nginx1-vm.ru-central1.internal
- web-nginx2-vm.ru-central1.internal
- elk-vm.ru-central1.internal
- kibana-vm.ru-central1.internal
- bastion-vm.ru-central1.internal
(это же значение в /etc/zabbix/zabbix_agent2.conf, параметр Hostname, — иначе будет ошибка «No active checks»; для бастиона отдельно: в инвентаре Ansible он зарегистрирован коротким именем bastion-vm, а в Zabbix — по FQDN, и Hostname агента должен совпадать именно с именем хоста в Zabbix)
2. Interfaces — Agent: внутренний IP машины, порт 10050, подключение по IP;
3. Templates — Linux by Zabbix agent: базовые метрики ОС — CPU, память, диски, сеть, доступность агента;
4. Host groups — Linux servers;
5. Для веб-серверов дополнительно — шаблон Nginx by Zabbix agent: метрики запросов и соединений со stub_status. Статистика вынесена на порт 8080, поэтому в макросах хоста задаём {$NGINX.STUB_STATUS.PORT}=8080 — без этого шаблон пойдёт на дефолтный порт 80 и метрики не соберёт;
6. На хосте zabbix-server дополнительно — шаблон Zabbix server health (самонаблюдение сервера: очереди, задержки, состояние поллеров) и группа Zabbix servers — центр мониторинга видит и самого себя.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-9.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-10.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-11.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-12.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-13.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-14.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-15.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-16.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-17.png>)

**Шаг 8. Метрики HTTP-запросов к веб-серверам**
```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.10.31 \ "curl -s http://127.0.0.1:8080/stub_status"
```
*Что делает команда и что видим:*
- проверяет, что на веб-серверах включён модуль nginx stub_status — эндпоинт, с которого шаблон Nginx by Zabbix agent снимает метрики (активные соединения, принятые запросы, статусы чтения/записи/ожидания);
- в ответе — живые значения: 5 активных соединений, сервер принял и обработал 3527 запросов, один запрос сейчас в Writing (отправляется клиенту), остальные в Waiting;
- эндпоинт отвечает на порту 8080 — том самом, который задан макросом {$NGINX.STUB_STATUS.PORT}=8080 из шага 7: связка «nginx ↔ макросы ↔ шаблон» собрана, шаблон будет собирать данные, а не пустоту.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-18.png>)

**Шаг 9. Создаём дашборд USE monitoring с thresholds**

Дашборд собран в Zabbix (Monitoring → Dashboards → Create dashboard, имя USE monitoring) по принципу USE (Utilization — утилизация, Saturation — насыщенность, Errors — ошибки) для ключевых ресурсов инфраструктуры: CPU, память, диски, сеть и веб-серверы nginx. Заливка под линиями графиков оставлена включённой — она улучшает визуальное считывание площади занятости ресурса. Мониторятся хосты стенда: bastion, web-nginx1, web-nginx2, zabbix-server, zabbix-frontend, elk, kibana.

| Виджет на дашборде | Что показывает (принцип USE) | Источник метрик |
|---|---|---|
| Host availability | **E** — доступность агентов (зелёная зона Available — агент отвечает серверу) | интерфейс агента (шаблон Linux by Zabbix agent) |
| Активные проблемы | **E** — текущие проблемы всех хостов на одном экране | триггеры Zabbix |
| CPU utilization | **U** — утилизация процессора, % по всем хостам | `system.cpu.util` |
| CPU load average | **S** — насыщенность CPU: очередь процессов (load average за 1 минуту) | `system.cpu.load[all,avg1]` |
| Memory utilization | **U** — занятая память, % по всем хостам | `vm.memory.size[pused]` |
| Disk space utilization (/) | **U** — заполненность корневого раздела, % | `vfs.fs.size[/,pused]` |
| Network traffic eth0 | **U** — входящий/исходящий трафик интерфейса | `net.if.in[eth0]`, `net.if.out[eth0]` |
| Nginx RPS | **U** — запросов в секунду к каждому веб-серверу | метрики stub_status (Nginx by Zabbix agent) |
| Nginx connections active | **U** — активные соединения веб-серверов: сумма соединений в чтении запроса (reading), отдаче ответа (writing) и keepalive-пуле (waiting) | метрики stub_status |
| Nginx connections dropped | **E** — отклонённые соединения nginx | метрики stub_status |
| Top hosts — CPU | **U** — хосты по утилизации CPU за период; полоски подсвечиваются по порогам 75 % (жёлтый) и 90 % (красный) | `system.cpu.util` |

**Пороги (thresholds) на виджетах:**
Пороговые линии заданы в настройках графиков (Thresholds виджета) как статические уровни и осознанно совмещены с уровнями срабатывания триггеров на тех же метриках: на одном кадре видно и фактическое значение, и границу нормы. Линия на графике и триггер настраиваются независимо, но откалиброваны друг по другу — это исключает расхождение между визуальным порогом и порогом оповещения.

| Виджет | Threshold | Триггер |
|---|---|---|
| CPU utilization | 90 % (жёлтая пунктирная линия) | срабатывает при CPU > 90 % в течение 5 минут |
| CPU load average | 2 (при 2 vCPU, оранжевая пунктирная линия) | срабатывает при load average (1m) > 2 в течение 5 минут |
| Disk space utilization (/) | 80 % (жёлтая) и 90 % (оранжевая) | Warning при > 80 %, Average при > 90 % |
| Nginx connections dropped | > 1 (оранжевая пунктирная линия) | срабатывает при появлении отклонённых соединений |
| Top hosts — CPU | подсветка полосок: 75 % (жёлтый), 90 % (красный) | визуальная индикация; триггеры те же, что на CPU utilization |
| Активные проблемы | — | любые сработавшие триггеры отображаются автоматически |

Для Memory utilization и Network traffic пороговые линии не установлены: память контролируется триггером (проблема появится в «Активные проблемы»), а сетевой трафик — переменная величина без фиксированной нормы; его избыток проявляется в ошибках, которые отслеживает виджет Nginx connections dropped.

*Что показывает дашборд (по скриншотам):*
- в виджете «Host availability» — 7 Available, счётчики Not available / Mixed / Unknown — по нулю: сервер мониторинга «видит» каждую машину под наблюдением;
- виджет «Активные проблемы» пуст («No data found») — на момент снимка триггеры не срабатывали, инфраструктура в норме;
- CPU utilization всех хостов находится в нижней части графика (кратковременные пики не выше ~17 %), пороговая линия 90 % проходит значительно выше фактических значений;
- load average стабилен и не приближается к пороговой линии 2: очередь процессов на каждом хосте близка к нулю;
- память занята в пределах ~15–18 % (стековая диаграмма), диски — около 20 %, обе пороговые линии (80 % и 90 %) проходят существенно выше;
- сетевой трафик eth0 лежит в диапазоне долей Мбит/с с кратковременным пиком ~1,8 Мбит/с — это фоновая активность мониторинга и служебных сервисов;
- графики nginx показывают стабильный поток запросов через балансировщик (RPS ~0,8), активные соединения удерживаются на уровне 4–5 с кратковременными пиками до 6, отклонённых соединений нет — линия порога >1 не пересекается значениями;
- в Top hosts — CPU самый загруженный хост — zabbix-frontend (15,50 %) — нагрузку создаёт рендеринг веб-интерфейса мониторинга; далее zabbix-server (3,43 %) и kibana (1,64 %) — работа самого Zabbix и стека ELK; веб-серверы в простое (0 %); значения ниже порога подсветки 75 %, полоски — в базовом цвете.

*Таким образом, дашборд закрывает все три оси модели USE:*
- утилизация (U) — графики CPU, памяти, дисков, сети, nginx и рейтинг Top hosts;
- насыщенность (S) — load average CPU;
- ошибки (E) — доступность агентов, активные проблемы и отклонённые соединения nginx.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-19.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-20.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-21.png>)

**Шаг 10. Проверка срабатывания триггера (демонстрация алертинга)**

Фиксируем исходное состояние web-nginx2 — на этой машине будем моделировать нагрузку.

```bash
date
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 "uptime; top -bn1 | head -3"
```
*Что делает команда и что видим:*
- date — фиксируем момент начала эксперимента: по времени будем сопоставлять терминал, график в Zabbix и появление проблемы;
- uptime — аптайм 4 часа 31 минута, load average 0.00, 0.00, 0.00: очередь процессов пуста, система простаивает;
- top — загрузка процессора 100.0 % id (idle): полезной нагрузки нет, из 96 задач все спят, аномалий нет;

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-22.png>)

- Monitoring → Problems — список проблем пуст («No data found»): на момент старта эксперимента триггеры не срабатывали;
- Monitoring → Latest data (фильтр: web-nginx2, CPU utilization) — значения на базовом уровне ~0,5 %: обе метрики по ядрам ниже 1 %, роста нет;
- дашборд USE monitoring — CPU utilization всех хостов в нижней части графика, линия порога 90 % проходит значительно выше; инфраструктура в норме;

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-23.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-24.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-25.png>)

Это точка отсчёта «до»: далее запускаем нагрузку и сравниваем состояние машины на каждом срезе.

**Шаг 11. Генерация нагрузки CPU**
```bash
date
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 \
  "nohup yes > /dev/null 2>&1 & nohup yes > /dev/null 2>&1 & top -bn1 | head -5"
```
*Что делает команда и что видим:*
- запускает два фоновых процесса yes — они бесконечно пишут пустую строку в stdout, перенаправленный в /dev/null: чистая загрузка CPU без записи на диск;
- два процесса — потому что у ВМ 2 vCPU, нагрузка накрывает оба ядра и поднимает утилизацию до ~100 %;
nohup ... & — процессы переживают завершение SSH-сессии и продолжают работать, пока мы ждём срабатывания триггера;
- в выводе top нагрузка видна сразу: доля id (idle) упала со 100.0 % до 3.1 % — процессор практически полностью занят (28.1 % us + 62.5 % sy), в системе появились 3 running-задачи — два процесса yes плюс сам top; - остаток раскладывается на 3.1 % wa (iowait) и 3.1 % st (steal — время, отнятое гипервизором на соседние ВМ:  признак того, что ВМ виртуальная);
- load average (0.02) ещё не отреагировал — это среднеминутная метрика, ей нужно время «набрать» нагрузку;
- нагрузка запущена в 20:19:02 — от этой точки отсчитываем 5-минутное окно триггера.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-26.png>)

**Шаг 12. Наблюдение срабатывания триггера в Zabbix**

1. Открываем веб-интерфейс Zabbix: http://89.169.136.230.
2. Monitoring → Hosts → web-nginx2 → Latest data — метрика CPU utilization ползёт вверх.
3. Через ~6 минут (окно триггера — «CPU > 90% for 5 minutes» плюс один цикл вычисления) переходим в Monitoring → Problems: проблема создана автоматически, без ручного вмешательства.

*Что видим:*
- в Latest data утилизация первого ядра достигла 100 %; второй элемент (0 %, последний опрос 50 секунд назад) ещё не обновился после старта нагрузки — элементы по ядрам опрашиваются раз в минуту, и его значение догонит нагрузку со следующим циклом;
- в Problems проблема зафиксирована автоматически: Severity — Warning, статус — PROBLEM, имя триггера — «Linux: High CPU utilization (over 90% for 5m)», хост — web-nginx2, длительность на момент снимка — 1 m 8 s; теги проблемы — `class: os`, `component: cpu`, `scope: performance` — стандартная разметка, унаследованная из шаблона Linux by Zabbix agent.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-27.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-28.png>)

*Что показывает этот шаг:* полный контур мониторинга — агент собирает метрику → сервер Zabbix вычисляет функцию триггера → проблема появляется в Problems. Живое доказательство работоспособности алертинга.

**Шаг 13. Фиксация срабатывания на графике**

1. В Zabbix открываем дашборд: Dashboards → переключатель All dashboards → USE monitoring.
2. Смотрим виджеты CPU utilization и CPU load average.

*Что видим:*
- линия CPU utilization web-nginx2 поднялась от нулевой базы и пробила пороговую линию >90 — визуальный порог и оповещение сработали согласованно;
- load average web-nginx2 вырос до 2 и коснулся пороговой линии >2 — очередь из двух процессов `yes` по числу vCPU;
- в виджете «Активные проблемы» отражается та же проблема: статус PROBLEM, Duration — 42 s — кадр снят через 42 секунды после срабатывания триггера, графики и виджет согласованы по времени; все три оси USE на одном экране: утилизация, насыщенность, ошибка;
- в Host availability все 7 хостов Available — доступность не пострадала: инцидент чисто по утилизации, без отказа узлов.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-29.png>)

*Что показывает этот шаг:* связывает в одном кадре реальную нагрузку, порог на графике (threshold) и факт срабатывания триггера.

**Шаг 14. Снятие нагрузки — проверка авто-разрешения проблемы**
```bash
date
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 "pkill yes; sleep 2; top -bn1 | head -3"
```
*Что делает команда и что видим:*
- kill yes убивает оба процесса по имени — нагрузка снята в 20:27:41;
- повторный top подтверждает: доля id вернулась к 100.0 %, а us и sy обнулились (0.0 us, 0.0 sy) — полезная нагрузка исчезла, в системе остался 1 running-процесс (сам top);
- при этом load average (1m) ещё показывает 2.00 — среднеминутная метрика обладает инерцией: очередь процессов опустела мгновенно, а её «память» рассосётся в течение минуты;
- инцидент закрывается штатно — без ручного подтверждения (acknowledge) в Zabbix: триггер сам увидит возвращение метрики под порог и закроет проблему.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-30.png>)

**Шаг 15. Проверяем разрешение проблемы в Zabbix**

1. Monitoring → Problems (фильтр Show — Recent problems, иначе разрешённая проблема в списке не отобразится).
2. Monitoring → Hosts → web-nginx2 → Latest data, метрика CPU utilization.
3. Dashboards → переключатель All dashboards → дашборд USE monitoring.

*Что видим:*
- в Problems проблема «Linux: High CPU utilization (over 90% for 5m)» по хосту web-nginx2 разрешена: Recovery time — 08:28:00 PM (зелёная отметка), менее минуты после снятия нагрузки (снятие в 20:27:41), Duration — 3 m; теги проблемы — `class: os`, `component: cpu`, `scope: performance`;
- полный цикл инцидента по меткам времени: нагрузка запущена в 20:19 → проблема создана в 20:25 (5-минутное окно триггера) → нагрузка снята в 20:27 → RESOLVED в 20:28 — весь контур сработал автоматически, от генерации события до его закрытия;
- в Latest data оба элемента CPU utilization обновились (Last check — 11 s и 1 m): утилизация ядер web-nginx2 снова на базовом уровне — 0.1168 % и 0 %, у первого элемента Change — −0.02502 %, зафиксирован спад; в отличие от Шага 12, отставание второго элемента исчезло — оба ядра догнали нагрузку и её снятие;
- на дашборде USE monitoring в виджете «Активные проблемы» строка той же проблемы с зелёным RESOLVED (Recovery time — 08:28:00 PM); линия CPU utilization web-nginx2 спадает со 100 % к базе, график CPU load average вернулся под пороговую линию >2 — визуализация подтверждает разрешение инцидента.

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-31.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-32.png>)

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-33.png>)

*Что показывает этот шаг:*закрывает логику триггера с двух сторон — срабатывание при превышении порога и автоматическое восстановление после его устранения; ручного вмешательства не потребовалось ни на одном из этапов.

**Вывод по разделу 4**
Развернута распределённая система мониторинга: Zabbix-сервер и фронтенд на выделенных ВМ, агенты Zabbix 2 на всех семи машинах, бастион и внутренние хосты связаны через прокси-jump. Настроены шаблоны Linux by Zabbix agent (базовые метрики ОС), Nginx by Zabbix agent (метрики stub_status с вынесенным на отдельный порт 8080 эндпоинтом) и Zabbix server health (самонаблюдение). Собран дашборд по методике USE с порогами, откалиброванными под триггеры. Демонстрация алертинга подтвердила полный жизненный цикл инцидента: срабатывание триггера при выходе утилизации CPU за порог 90 % и автоматическое разрешение проблемы после снятия нагрузки — без ручного вмешательства на любом из этапов. На снимке — вся история инцидента на одном графике: плато утилизации ~100 % (12-05 08:22 PM), спад после снятия нагрузки, возврат к базе; в 20:43 нагрузка запущена повторно — второй пик до ~68 % подтверждает воспроизводимость срабатывания контура, при этом пик не превысил порог 90 % и не породил новую проблему: триггер отработал строго по своему условию. В виджете «Активные проблемы» — «No data found»: разрешённые проблемы уходят из него автоматически, история доступна в Monitoring → Problems (Recent problems / History).

![alt text](<Screenshots/04-Monitoring-Zabbix/Мониторинг-Zabbix 4-34.png>)

---


## 5. Логи (Docker + Ansible: Elasticsearch, Kibana, Filebeat)

Инфраструктура из разделов 2–4 работает и наблюдается метриками, но метрики отвечают на вопрос «что происходит с системой», а не «что происходило» — история событий не собирается. Раздел 5 разворачивает централизованный сбор логов: Elasticsearch и Kibana в контейнерах Docker на выделенных ВМ, Filebeat на веб-серверах, — деплоит всё плейбуками Ansible и на практике проверяет полный конвейер: HTTP-запрос → nginx → лог-файл → Filebeat → Elasticsearch → Kibana.

**Шаг 1. Развёртывание ELK-стека плейбуком elk.yml**
```bash
ansible-playbook elk.yml -i inventory/hosts.ini
```
*Что делает команда и что видим:*
- плейбук выполняет весь деплой автоматически: устанавливает docker.io и docker-compose на elk-vm и kibana-vm; настраивает vm.max_map_count=262144 (записывает в /etc/sysctl.d/99-elk.conf — Elasticsearch требует минимум 262144 карты памяти на процесс для mmap Lucene-индексов, без этого контейнер падает при старте с ошибкой max virtual memory areas vm.max_map_count [65530] is too low); создаёт каталоги /opt/elk/data и /opt/elk/backup с правами 1000:1000 (UID 1000 — пользователь elasticsearch внутри официального контейнера: без этих прав контейнер не сможет писать в volume и упадёт с ошибкой доступа к data directory); копирует compose-файлы из каталога ELK/ и запускает docker-compose up -d;
- ход деплоя виден по задачам с русскими именами: [vm.max_map_count] → [Каталоги данных созданы] → [Каталог elk создан] → [Compose-файл скопирован] → [Elasticsearch запущен] — и аналогичный play для Kibana; каждую задачу плейбук выполнил со статусом changed, то есть внёс целевое изменение;
- PLAY RECAP фиксирует итог: elk-vm — ok=8, changed=6, kibana-vm — ok=6, changed=4, на обоих хостах failed=0 и unreachable=0; changed=6 на elk-vm — это в точности шесть видимых задач настройки и запуска, оставшиеся ok — сбор фактов и задачи, не требовавшие изменений;
- compose-файлы используют официальные образы Elastic с зафиксированной версией: docker.elastic.co/elasticsearch/elasticsearch:8.19.25 и docker.elastic.co/kibana/kibana:8.19.25 — версии совпадают, это условие совместимости стека;
- выбор Docker: официальная документация Elasticsearch рекомендует развёртывание в контейнерах на официальных образах;
- образы тянутся из интернета через NAT-шлюз — у приватных ВМ внешних IP нет;
- ручную на ВМ ничего не ставилось и не запускалось — это автоматизация через IaC.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-1.png>)

**Шаг 2. Проверка Elasticsearch**
```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.20.40 \
  "curl -s localhost:9200 | head -5; curl -s localhost:9200/_cluster/health?pretty"
```
*Что делает команда и что видим:*
- первая часть — приветствие API Elasticsearch: cluster_name — docker-cluster, версия 8.19.25; имя ноды — 64aff7ddaa52, это container ID: node.name в compose не задан, Elasticsearch взял идентификатор контейнера;
- вторая — _cluster/health: status — green, timed_out — false, number_of_nodes — 1; кластер одноузловой —  это ожидаемая конфигурация, green при одном узле означает, что все primary-шарды на месте;
- active_shards — 35, active_shards_percent_as_number — 100.0: не просто green, а все шарды распределены; хранилище логов поднято и отвечает на порту 9200.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-2.png>)

**Шаг 3. Проверка доступности Elasticsearch с других ВМ**
```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.0.40 \
  "curl -s -m 5 http://192.168.20.40:9200/_cluster/health?pretty | head -5"
```
*Что делает команда и что видим:*
- с ВМ kibana-vm (публичная подсеть) обращаемся к Elasticsearch на порту 9200 — ответ приходит за пределами таймаута -m 5: status green, number_of_nodes 1;
- межсетевой трафик разрешён Security Groups: порт 9200 на elk-vm открыт для kibana-vm и веб-серверов (Filebeat), но закрыт для остальных;
- шаг доказывает корректность настроенных Security Groups — доступ именно к нужным портам.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-3.png>)

**Шаг 4. Проверка Kibana**
```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.0.40 \
  "sudo docker ps; sudo docker logs kibana 2>&1 | grep -i -E 'running at|available' | tail -5"
```
*Что делает команда и что видим:*
- docker ps показывает запущенный контейнер kibana — образ kibana:8.19.25 (фиксация версии подтверждается независимо от compose), статус Up, порт 0.0.0.0:5601→5601/tcp;
- docker logs подтверждает, что Kibana соединилась с Elasticsearch (адрес в compose: 192.168.20.40 — внутренняя сеть, наружу логи не уходят) и начала слушать порт 5601: в логах видны строки о готовности security/fleet/licensing-плагинов и финальное «Kibana is now available»;
- timestamps в логах контейнера показывают время старта — контейнер поднялся за несколько минут до снимка.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-4.png>)

**Шаг 5. Доступ к веб-интерфейсу Kibana**

Kibana наружу не торчит — порт 5601 в sg-kibana открыт только от sg-bastion, поэтому доступ через SSH-туннель:
```bash
BASTION=89.169.134.170
ssh -L 5601:localhost:5601 -J ubuntu@$BASTION ubuntu@192.168.0.40
```
1. В браузере открываем http://localhost:5601 — туннель прокидывает порт Kibana с ВМ на локальную машину; welcome-экран Kibana подтверждает: SSH-сессия установлена именно с kibana-vm (в выводе сессии — IPv4 eth0: 192.168.0.40).

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-5.png>)

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-6.png>)

2. Контрольная проверка кластера изнутри Kibana — в Dev Tools выполняем GET _cluster/health?pretty: ответ green. Кластер подтверждён тремя независимыми срезами: с самого elk-vm (Шаг 2), с kibana-vm через curl (Шаг 3) и изнутри веб-интерфейса.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-7.png>)

**Шаг 6. Проверка состояния логов nginx перед установкой Filebeat**
```bash
ansible webservers -m ping -i inventory/hosts.ini
ansible webservers -b -m shell -a "ls -l /var/log/nginx/" -i inventory/hosts.ini
ansible webservers -m shell -a "curl -s -m 5 http://192.168.20.40:9200 | head -c 300" -i inventory/hosts.ini
```
*Что делают команды — три предпроверки перед деплоем Filebeat:*
- доступность веб-серверов: ping — pong на web-nginx1-vm и web-nginx2-vm;
- наличие файлов логов nginx: access.log и error.log есть на обеих ВМ;
- достижимость Elasticsearch с веб-серверов: оба получают ответ с version 8.19.25, cluster docker-cluster.

*Что делает этот шаг:* деплой Filebeat начинается только после проверки всех предпосылок — это воспроизводимый процесс.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-8.png>)

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-9.png>)

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-10.png>)

**Шаг 7. Развёртывание Filebeat на веб-серверах**
```bash
ansible-playbook filebeat-playbook.yml -i inventory/hosts.ini
```
*Что делает команда и что видим:*
- плейбук на обеих веб-ВМ выполняет цепочку задач: добавление GPG-ключа Elastic → подключение официального репозитория → установка Filebeat → раскатка конфигурации filebeat.yml → включение и запуск сервиса — все задачи со статусом changed, то есть внесли целевое изменение;
- рестарт сервиса оформлен handler'ом (RUNNING HANDLER [filebeat : Restart filebeat]): Filebeat перезапускается только при фактическом изменении конфигурации — повторный запуск плейбука на неизменённой машине рестарта не вызовет;
- PLAY RECAP: на обоих хостах ok=7, changed=6, failed=0 — шесть changed-задач в точности соответствуют перечисленным выше, седьмая ok — сбор фактов;
- конфигурация идентична на обеих ВМ, потому что раскатывается из одного шаблона Ansible;
- один плейбук — оба сервера — оба лога: вручную на веб-ВМ ничего не ставилось.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-11.png>)

**Шаг 8. Проверка filebeat и его конфигурации**
```bash
ansible webservers -b -m shell -a "systemctl is-active filebeat" -i inventory/hosts.ini
ansible webservers -b -m shell -a "grep -A5 'paths' /etc/filebeat/filebeat.yml" -i inventory/hosts.ini
ansible webservers -b -m shell -a "grep -A2 'output.elasticsearch' /etc/filebeat/filebeat.yml" -i inventory/hosts.ini
```
*Что делают команды и что видим:*
- сервис filebeat — active на обеих веб-ВМ;
- в конфиге указаны оба лога nginx: paths — ['/var/log/nginx/access.log', '/var/log/nginx/error.log'];
- выход настроен на Elasticsearch: output.elasticsearch — hosts: ["192.168.20.40:9200"], protocol http — внутренняя сеть, наружу логи не уходят;
- в конфиге задействованы processors — add_host_metadata и add_fields: Filebeat помечает каждую запись хостом-источником — именно это позволит в Kibana различать логи web-nginx1 и web-nginx2.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-12.png>)

**Шаг 9. Генерация тестового трафика и проверка индексов**
```bash
for i in 1 2 3 4 5; do curl -s -o /dev/null http://84.201.172.37/; done

# логи в файл попадают не мгновенно — filebeat читает их с задержкой
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.20.40 "curl -s localhost:9200/_cat/indices?v | grep filebeat"
```
*Что делают команды и что видим:*
- генерируем реальные HTTP-запросы к сайту через балансировщик (чтобы в логах появился свежий трафик), затем на elk-vm проверяем список индексов;
- _cat/indices показывает индекс filebeat-8.19.25 и количество документов — 29 779: Filebeat подхватил не только свежие запросы, но и накопленную историю логов (access.log обоих серверов весил ~1,2 МБ ещё на Шаге 6);
- статус индекса — yellow, и это норма для одноузлового кластера: у индекса 1 primary + 1 replica, а реплике негде разместиться — второй ноды нет; primary на месте, данные доступны, но отказоустойчивости на уровне реплик в стенде сознательно нет;
- имя индекса — filebeat-8.19.25 без датовой суффиксы: шаблон индекса задан фиксированным, вся история лежит в одном индексе.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-13.png>)

*Что делает этот шаг:* замыкает цепочку: запрос → балансировщик → nginx → access.log → Filebeat → Elasticsearch. Видно количество принятых документов.

**Шаг 10. Проверка логов в Kibana**

```bash
BASTION=89.169.134.170
ssh -L 5601:localhost:5601 -J ubuntu@$BASTION ubuntu@192.168.0.40
```
1. В браузере открываем http://localhost:5601 — туннель прокидывает порт Kibana с ВМ на локальную машину; welcome-экран Kibana подтверждает: SSH-сессия установлена именно с kibana-vm (в выводе сессии — IPv4 eth0: 192.168.0.40).
2. Management → Stack Management → Data Views → Create data view → Name — filebeat-logs, Index pattern — filebeat-*, поле времени @timestamp. Kibana подтверждает: «Your index pattern matches 1 source» — ровно тот индекс filebeat-8.19.25, который показал _cat/indices в Шаге 9.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-14.png>)

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-15.png>)

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-16.png>)

3. Discover — выбираем data view filebeat-logs. В списке записей видны логи обеих веб-ВМ — agent.name: web-nginx1-vm (host.ip 192.168.10.31) и web-nginx2-vm (192.168.20.32); различение хостов построено на processors add_host_metadata из Шага 8. Гистограмма равномерная, ~40–60 записей на 30-секундный интервал — это постоянный фон health-check запросов от балансировщика: система непрерывно пингует сама себя, и это видно в логах.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-17.png>)

4. Полнотекстовый поиск по слову nginx: совпадения подсвечиваются в двух полях — log.file.path (путь к файлу) и service.name (метка из add_fields).

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-18.png>)

5. Фильтрация по содержимому сообщения: поиск message: "Envoy/HC" отбирает записи health-check от балансировщика — GET / со статусом 200 от обоих веб-серверов; балансировочный трафик отделён от пользовательского.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-19.png>)

6. Поиск message: "stub_status": в логах видны запросы GET /stub_status от 127.0.0.1 с User-Agent «Zabbix 7.0.32» — Zabbix-агент опрашивает эндпоинт метрик, настроенный в разделе 4 (порт 8080). Мониторинг раздела 4 и логи раздела 5 подтверждают друг друга: одни и те же события видны и в метриках, и в журнале.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-20.png>)

7. Эксперимент с ошибкой 404. Применяем фильтр log.file.path is /var/log/nginx/error.log — «No results match your search criteria»: error.log пуст, ошибок ещё нет.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-21.png>)

8. Генерируем ошибку на web-nginx1 — запрос к несуществующей странице:
```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.10.31 \
  "curl -s -o /dev/null http://localhost/несуществующая-страница"
```
![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-22.png>)

9. Обновляем Discover: появляется ровно одна запись — @timestamp 22:07:33.420, agent.name web-nginx1-vm, log.file.path — /var/log/nginx/error.log; логи попадают в хранилище не мгновенно — Filebeat читает файлы с задержкой, как в Шаге 9. Кириллический URL в логе записан процент-энкодом.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-23.png>)

10. Повторяем эксперимент на web-nginx1 — в Discover уже две записи (22:07:33 и 22:18:03): воспроизводимость конвейера подтверждена на первом сервере.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-24.png>)

11. Тот же запрос на web-nginx2 — симметрия эксперимента, обе веб-ВМ проверены одной командой:
```bash
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 \
  "curl -s -o /dev/null http://localhost/несуществующая-страница"
```

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-25.png>)

12. Финальная проверка Discover: три записи — 22:07:33 (web-nginx1), 22:18:03 (web-nginx1), 22:29:13 (web-nginx2, host.ip 192.168.20.32); на гистограмме три отдельных пика (22:08, 22:18, 22:29) — каждое срабатывание видно отдельно. Конвейер ошибок проверен на обеих ВМ: запрос → nginx → error.log → Filebeat → Elasticsearch → Kibana.

![alt text](<Screenshots/05-Logs-Elk/Логи-Elk 5-26.png>)

*Что показывает этот шаг:* замыкает конвейер с двух сторон — успешный трафик и ошибки собираются в одном хранилище и доступны в одном Discover; эксперимент с 404 проведён на обеих веб-ВМ и трижды подтверждён на графике. Попутно показана согласованность разделов 4 и 5: запросы Zabbix-агента к stub_status видны и в метриках мониторинга, и в логах.

**Вывод по разделу 5**
Развернут централизованный сбор логов: Elasticsearch и Kibana — в Docker на выделенных ВМ (образы Elastic 8.19.25, плейбук elk.yml), Filebeat — на обеих веб-ВМ плейбуком filebeat-playbook.yml со сбором access.log и error.log nginx и отправкой в Elasticsearch по внутренней сети. Доступ ограничен Security Groups: порт 9200 — только Kibana и веб-серверам, порт 5601 — только через SSH-туннель от бастиона. Демонстрация подтвердила полный конвейер: запрос → nginx → лог-файл → Filebeat → Elasticsearch → Kibana — как для успешного трафика (индекс filebeat-8.19.25, 29 779 документов, включая накопленную историю), так и для ошибок (404-запросы, сгенерированные на обеих веб-ВМ, дошли до Discover по фильтру log.file.path — три записи, три пика на гистограмме). Статус индекса yellow — норма для одноузлового кластера: primary-шарды на месте, реплике негде разместиться. Дополнительно показана согласованность разделов: запросы Zabbix-агента к stub_status видны и в метриках (раздел 4), и в логах — одни и те же события наблюдаемы двумя независимыми контурами.

---


## 6. Сеть (Yandex Cloud VPC + Terraform)

В разделе 2 инфраструктура развёрнута как набор узлов, но сетевая топология, ограничения доступа и правила трафика ещё не оформлены явно. Раздел 6 описывает организацию сети стенда в Yandex Cloud: единую VPC с публичной и приватными подсетями в двух зонах доступности, NAT-шлюз для исходящего трафика приватных ВМ и группы безопасности, ограничивающие доступ к каждому сервису только нужными портами. Всё создаётся кодом Terraform и зафиксировано на схеме сети.

### Схема сети

Схема сети для лучшей визуализации была создана в https://mermaid.live/.

```mermaid
graph LR
    INT[Internet]

    subgraph SUB1["Публичная подсеть 192.168.0.0/24, зона ru-central1-a"]
        ALB["ALB (зона a)<br/>84.201.172.37"]
        BAST["bastion-vm<br/>89.169.134.170<br/>192.168.0.20"]
        ZF["zabbix-frontend-vm<br/>89.169.136.230<br/>192.168.0.30"]
        KB["kibana-vm<br/>51.250.65.141<br/>192.168.0.40"]
    end

    subgraph SUB1B["Публичная подсеть 192.168.30.0/24, зона ru-central1-d"]
        ALB2["ALB (зона d)"]
    end

    subgraph SUB2["Приватная 192.168.10.0/24, зона ru-central1-a"]
        W1["web-nginx1-vm<br/>192.168.10.31"]
        ZS["zabbix-server-vm<br/>192.168.10.50"]
        PG[("PostgreSQL<br/>5432")]
    end

    subgraph SUB3["Приватная 192.168.20.0/24, зона ru-central1-d"]
        W2["web-nginx2-vm<br/>192.168.20.32"]
        ELK["elk-vm<br/>192.168.20.40<br/>ES 9200"]
    end

    NAT["NAT-шлюз"]

    INT -->|"80/443"| ALB
    INT -->|"80/443"| ALB2
    INT -->|"SSH 22"| BAST
    INT -->|"80"| ZF

    ALB -->|80| W1
    ALB -->|80| W2
    ALB2 -->|80| W1
    ALB2 -->|80| W2

    BAST -->|"SSH 22"| W1
    BAST -->|"SSH 22"| W2
    BAST -->|"SSH 22"| ZS
    BAST -->|"SSH 22"| ELK
    BAST -->|"SSH 22"| ZF
    BAST -->|"SSH 22"| KB

    ZS -->|"опрос агентов 10050"| W1 & W2 & ELK & BAST & KB & ZF

    ZF -->|10051| ZS
    ZS --> PG
    W1 & W2 -.->|"Filebeat 9200"| ELK
    KB -->|9200| ELK

    NAT -.-> INT

    style INT fill:#F8BBF0,stroke:#C2185B,stroke-width:2px
    style ALB fill:#FFF3E0,stroke:#FF8F00,stroke-width:2px
    style ALB2 fill:#FFF3E0,stroke:#FF8F00,stroke-width:2px
    style BAST fill:#FFF8E1,stroke:#FFA000,stroke-width:2px
    style ZF fill:#FFF9C4,stroke:#FBC02D,stroke-width:2px
    style KB fill:#FFF9C4,stroke:#FBC02D,stroke-width:2px
    style W1 fill:#E0F7FA,stroke:#00838F,stroke-width:2px
    style W2 fill:#E0F7FA,stroke:#00838F,stroke-width:2px
    style ZS fill:#E8F5E9,stroke:#2E7D32,stroke-width:2px
    style ELK fill:#F3E5F5,stroke:#7B1FA2,stroke-width:2px
    style PG fill:#FFEBEE,stroke:#C62828,stroke-width:2px
    style NAT fill:#D4F1F5,stroke:#26A69A,stroke-width:2px

    style SUB1 fill:#E3D4F0,stroke:#8E44AD,stroke-width:2px
    style SUB1B fill:#E3D4F0,stroke:#8E44AD,stroke-width:2px
    style SUB2 fill:#FFE3C6,stroke:#F57C00,stroke-width:2px
    style SUB3 fill:#D2F5E4,stroke:#3EB489,stroke-width:2px
```

![alt text](<Screenshots/06-Network/Сеть 6-1.png>)

*Схема отражает топологию:* публичные узлы (bastion-vm, zabbix-frontend-vm, kibana-vm) имеют публичные адреса, но внешний трафик принимает не каждый из них: веб-порт открыт только через балансировщик, Zabbix UI — на порту 80, а порт 5601 у Kibana закрыт от интернета группой безопасности — интерфейс логов доступен только через SSH-туннель с бастиона. Веб-серверы, zabbix-server и Elasticsearch изолированы в приватных подсетях двух зон доступности (ru-central1-a и ru-central1-d) и не имеют публичных адресов. Административный доступ к приватным ВМ — только через бастион (SSH 22, ProxyJump); исходящий трафик приватных узлов идёт через NAT-шлюз. На схеме также показан конвейер наблюдаемости: Zabbix Server опрашивает агентов на каждой ВМ по порту 10050, Filebeat доставляет логи nginx с веб-серверов в Elasticsearch (9200), Kibana читает данные из того же хранилища.

**Шаг 1. Состав сети**

| Подсеть | Диапазон | Зона | Хосты внутри |
|---|---|---|---|
| Публичная | `192.168.0.0/24` | ru-central1-a | bastion, zabbix-frontend, kibana, ALB (узел зоны a) |
| Публичная (ALB) | `192.168.30.0/24` | ru-central1-d | ALB (узел зоны d) |
| Приватная 1 | `192.168.10.0/24` | ru-central1-a | web-nginx1, zabbix-server |
| Приватная 2 | `192.168.20.0/24` | ru-central1-d | web-nginx2, elk |

![alt text](<Screenshots/06-Network/Сеть 6-2.png>)

*Что делает этот шаг:* показывает, что приватные ВМ не имеют внешних IP, веб-порт доступен только через балансировщик, SSH — только через бастион. Балансировщик ALB размещён в двух зонах доступности (a и d): в зоне a он использует общую публичную подсеть, в зоне d — отдельную `192.168.30.0/24`, что обеспечивает устойчивость приёма трафика к отказу зоны.

**Шаг 2. Бастион: сквозная проверка SSH на все ВМ**
```bash
BASTION=89.169.134.170
for ip in $BASTION 192.168.0.40 192.168.0.30 192.168.10.31 192.168.10.50 192.168.20.32 192.168.20.40; do
  if [ "$ip" = "$BASTION" ]; then
    opts=""
  else
    opts="-J ubuntu@$BASTION"
  fi
  if ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new $opts \
      ubuntu@$ip 'echo OK - $(hostname)' 2>/dev/null; then
    :
  else
    echo "FAIL: $ip"
  fi
done
```
*Что делает команда:* цикл проходит по всем семи ВМ. Для бастиона подключение прямое, для остальных — с опцией -J (ProxyJump), т.е. строго через бастион. BatchMode=yes запрещает интерактивные подсказки — если авторизация по ключу не настроена, хост помечается FAIL вместо зависания.

![alt text](<Screenshots/06-Network/Сеть 6-3.png>)

*Что делает этот шаг:* проверяем, что все семь ВМ управляемы по SSH, а доступ к приватному контуру проходит через jump host.

**Шаг 3. Доказательство изоляции приватных ВМ**

Выполняем попытки прямого подключения со своего компьютера ко всем приватным ВМ — каждая должна завершиться таймаутом:

```bash
for ip in 192.168.10.31 192.168.10.50 192.168.20.32 192.168.20.40; do
  ssh -o BatchMode=yes -o ConnectTimeout=5 ubuntu@\$ip 'echo REACHED' 2>/dev/null \
    && echo "ОШИБКА: $ip доступен напрямую" || echo "OK: $ip — таймаут, напрямую недоступен"
done
```

![alt text](<Screenshots/06-Network/Сеть 6-4.png>)

*Что делает этот шаг:* в связке с шагом 2 доказывает изоляцию приватного контура: через бастион доступ есть, напрямую — нет.

**Шаг 4. Порт 22 — единственный открытый порт бастиона**

В консоли Yandex Cloud → VPC → Группы безопасности → sg-bastion проверяем входящие правила: ровно одно — TCP 22, источник 0.0.0.0/0. Исходящий трафик разрешён полностью (0.0.0.0/0, 0–65535).

![alt text](<Screenshots/06-Network/Сеть 6-5.png>)

*Что делает это правило:* реализует концепцию bastion host — ВМ с публичным адресом, где открыт только SSH, а всё остальное закрыто. Через него идёт весь административный доступ: SSH-jump на приватные ВМ, SSH-туннель до Kibana, Ansible через ProxyJump.

**Шаг 5. Настраиваем правила Security Group для остальных сервисов**

Все группы определены в Terraform (security-groups.tf) и привязаны к сети network-monitoring. Принцип: снаружи открыт только необходимый минимум, между сервисами доступ разрешён по ссылкам на конкретные security group (а не по подсетям), исходящий трафик разрешён всем — для установки пакетов и работы агентов.

| Security Group | Направление | Порт | Источник / Назначение | Назначение правила |
|---|---|---|---|---|
| sg-bastion | ingress | 22 | `0.0.0.0/0` | SSH-доступ к бастиону снаружи |
| sg-bastion | egress | 0–65535 | `0.0.0.0/0` | исходящий трафик бастиона |
| sg-alb | ingress | 80 | `0.0.0.0/0` | HTTP от пользователей |
| sg-alb | ingress | 443 | `0.0.0.0/0` | HTTPS от пользователей |
| sg-alb | egress | 0–65535 | `192.168.0.0/16` | трафик до таргетов и healthcheck |
| sg-web | ingress | 80 | SG `sg-alb` | HTTP только от балансировщика |
| sg-web | ingress | 22 | SG `sg-bastion` | SSH только через бастион |
| sg-web | ingress | 10050 | SG `sg-zabbix-server` | Zabbix agent (ответ на запрос сервера) |
| sg-web | egress | 0–65535 | `0.0.0.0/0` | исходящий трафик |
| sg-elk | ingress | 9200 | `192.168.0.0/16` | Elasticsearch API из приватной сети |
| sg-elk | ingress | 9300 | `192.168.0.0/16` | transport-протокол ES между узлами |
| sg-elk | ingress | 22 | SG `sg-bastion` | SSH через бастион |
| sg-elk | egress | 0–65535 | `0.0.0.0/0` | исходящий трафик |
| sg-kibana | ingress | 5601 | SG `sg-bastion` | Kibana UI только через бастион |
| sg-kibana | ingress | 22 | SG `sg-bastion` | SSH через бастион |
| sg-kibana | egress | 0–65535 | `0.0.0.0/0` | исходящий трафик |
| sg-zabbix-server | ingress | 10051 | SG `sg-zabbix-frontend` | Zabbix frontend к серверу (запросы UI) |
| sg-zabbix-server | ingress | 5432 | `192.168.0.0/16` | PostgreSQL: подключения изнутри VPC (192.168.0.0/16) — к базе подключается frontend-ВМ |
| sg-zabbix-server | ingress | 22 | SG `sg-bastion` | SSH через бастион |
| sg-zabbix-server | egress | 0–65535 | `0.0.0.0/0` | исходящий трафик (обновление пакетов, работа агентов и сервисов) |
| sg-zabbix-frontend | ingress | 80 | `0.0.0.0/0` | Zabbix UI снаружи |
| sg-zabbix-frontend | ingress | 22 | SG `sg-bastion` | SSH через бастион |
| sg-zabbix-frontend | egress | 0–65535 | `0.0.0.0/0` | исходящий трафик |

![alt text](<Screenshots/06-Network/Сеть 6-6.png>)

![alt text](<Screenshots/06-Network/Сеть 6-7.png>)

![alt text](<Screenshots/06-Network/Сеть 6-8.png>)

![alt text](<Screenshots/06-Network/Сеть 6-9.png>)

![alt text](<Screenshots/06-Network/Сеть 6-10.png>)

![alt text](<Screenshots/06-Network/Сеть 6-11.png>)

![alt text](<Screenshots/06-Network/Сеть 6-12.png>)

*Что делает этот шаг:* каждая группа сервисов получает только те входящие порты, которые нужны для её роли.

**Ключевые решения безопасности:**
- **Веб-серверы закрыты от интернета:** порт 80 принимает трафик только от группы sg-alb — напрямую на nginx из сети попасть нельзя;
- **Вся админка через бастион:** SSH на веб-серверы, Elasticsearch, Kibana и Zabbix разрешён только от sg-bastion — по цепочке «свой компьютер → бастион → приватная ВМ»;
- **Kibana не торчит наружу:** интерфейс логов доступен только с бастиона (порт 5601) — пользователи интернета его не видят;
- **Zabbix:** два порта с разной ролью. Порт 10051 — «приёмная» Zabbix Server: сюда frontend ходит за данными мониторинга. Порт 5432 — PostgreSQL на ВМ zabbix-server-vm: ingress-правило открывает подключения к базе из приватной сети (192.168.0.0/16) — к базе подключается Frontend-ВМ, которая читает и пишет данные мониторинга;
- **Агенты Zabbix не требуют открытых портов наружу:** для опроса веб-серверов порт 10050 открыт только от группы sg-zabbix-server — при пассивной проверке соединение инициирует сервер, а не агент;
- **Elasticsearch** слушает 9200/9300 только внутри приватной сети (192.168.0.0/16) — доступ из интернета исключён;
- **Снаружи остаются только:** SSH бастиона (22), HTTP/HTTPS балансировщика (80/443) и Zabbix UI (80) — минимальная внешняя поверхность атаки. Zabbix UI при этом открыт по HTTP без шифрования — осознанное упрощение учебного стенда: в продакшене здесь нужен HTTPS или ограничение по IP.

Каждая группа проверена в консоли Yandex Cloud: снимки экранов правил sg-bastion, sg-alb, sg-web, sg-elk, sg-kibana, sg-zabbix-server, sg-zabbix-frontend приложены к разделу. Сетка также содержит группу default-sg — она остаётся неиспользуемой: все ВМ привязаны к специализированным группам.

**Шаг 6. Исходящий интернет приватных ВМ через NAT-шлюз**
```bash
ansible webservers -m shell -a "curl -s -m 5 -o /dev/null -w '%{http_code}' https://ya.ru" -i inventory/hosts.ini
ansible webservers -m shell -a "curl -s -m 5 ifconfig.me" -i inventory/hosts.ini
```

![alt text](<Screenshots/06-Network/Сеть 6-13.png>)

*Что делают команды:*
- первая команда проверяет выход в интернет с приватных ВМ;
- вторая показывает внешний IP, с которого выходит трафик: это адреса NAT-шлюза, а не ВМ — у веб-серверов внешних IP нет вообще. NAT-шлюз Yandex Cloud использует динамические публичные адреса из пула: они могут различаться между соединениями и их нельзя зарезервировать — это документированное поведение сервиса. Без NAT приватные ВМ не могли бы даже установить пакеты nginx и filebeat.

**Шаг 7. Ansible через бастион (ProxyCommand он же ProxyJump)**

Инвентарь `inventory/hosts.ini` построен на внутренних FQDN Yandex Cloud — IP-адресов приватных ВМ в нём нет. Единственный публичный адрес — у бастиона, он задан в двух местах: `ansible_host` для группы `bastion` и ProxyJump в `[all:vars]`. Внутренние имена `*.ru-central1.internal` разрешаются не на рабочей машине, а на бастионе: при ProxyJump SSH передаёт имя целевого хоста jump-хосту, и тот резолвит его через внутренний DNS Yandex Cloud.

Ключевые части конфигурации (полный файл — в репозитории, `ansible/inventory/hosts.ini`):

```ini
[bastion]
bastion-vm ansible_host=89.169.134.170

[webservers]
web-nginx1-vm.ru-central1.internal zone=ru-central1-a
web-nginx2-vm.ru-central1.internal zone=ru-central1-d

[linux:children]
webservers
elk
kibana
zabbix

[all:vars]
ansible_user=ubuntu
ansible_ssh_common_args='-o ProxyJump=89.169.134.170'

[bastion:vars]
ansible_ssh_common_args=''
```
*Что делает эта конфигурация:*
- ProxyJump в [all:vars] применяется ко всем группам сразу — каждый плейбук Ansible ходит на приватные ВМ через бастион автоматически, туннель строится для каждой задачи;
- для группы bastion переменная переопределена пустой строкой: подключение к самому бастиону идёт напрямую, без вложенного jump;
- группы выстроены иерархически: linux собирает все управляемые машины (webservers, elk, kibana, zabbix), поэтому плейбук zabbix-agent ставит агенты на все ВМ одной командой;
- ansible_python_interpreter задан явно — на Ubuntu 22.04 без него Ansible ищет python в нестандартных путях;
метки zone=ru-central1-a — пользовательские аннотации для наглядности, Ansible их не использует;
- публичный IP бастиона вписан из terraform output и обновляется после каждого пересоздания инфраструктуры.

**Вывод по разделу 6:**
Сеть развёрнута кодом Terraform: единая VPC с двумя публичными и двумя приватными подсетями в двух зонах доступности, NAT-шлюз для исходящего трафика приватных ВМ и семь специализированных групп безопасности. Проверки подтвердили расчётную топологию: все семь ВМ управляемы по SSH, но только через бастион (ProxyJump), прямые подключения к приватному контуру завершаются таймаутом, приватный выход в интернет идёт через NAT-шлюз. Внешняя поверхность атаки сведена к минимуму — SSH бастиона (22), HTTP/HTTPS балансировщика (80/443) и Zabbix UI (80); доступ между сервисами разрешён по ссылкам на группы безопасности; для Elasticsearch (9200/9300) и PostgreSQL (5432) — по адресам внутренней сети VPC (192.168.0.0/16), а Kibana (5601) и Elasticsearch (9200/9300) недоступны из интернета.


## 7. Резервное копирование (Terraform + Yandex Cloud)

Резервное копирование реализовано как код: Terraform-ресурс ежедневно снимает снапшоты всех дисков с хранением 7 дней. В разделе показаны параметры политики в коде, проверка восстановления диска из снапшота и подтверждение автоматического срабатывания расписания.

**Шаг 1. Реализация политики бэкапов как кода (Terraform-ресурс snapshot-schedule)**

Политика бэкапов реализована кодом в snapshots.tf (ресурс yandex_compute_snapshot_schedule.daily-7d) и применена при развёртывании инфраструктуры на Этапе 1.

Параметры политики приведены в таблице ниже:

| Параметр | Значение в коде | Пояснение |
| --- | --- | --- |
| Ресурс | `yandex_compute_snapshot_schedule.daily-7d` | Нативный ресурс Terraform для snapshot-политик Yandex Cloud |
| Файл | `snapshots.tf` | Политика хранится в общем репозитории Terraform-кода проекта |
| Расписание | `expression = "30 13 * * ?"` | Ежедневный запуск в 13:30 UTC (16:30 по московскому времени) |
| Срок хранения | `retention_period = "168h"` | 7 дней; устаревшие снапшоты удаляются автоматически |
| Метка снапшотов | `snapshot_spec.description = "project-monitoring"` | Единая подпись у всех снапшотов политики — удобна для поиска в консоли |
| Охват | `disk_ids = concat([for vm in yandex_compute_instance.vm : vm.boot_disk[0].disk_id], [yandex_compute_disk.data-disk-web-nginx2.id])` | Под бэкап попадают загрузочные диски всех ВМ и data-диск web-nginx2-vm; boot-часть списка формируется автоматически из кода — новые машины включаются в политику без правки расписания, data-диски добавляются явно |

**Шаг 2. Проверка расписания в коде**
```bash
grep "expression" /home/mila/git-project/diploma/terraform/snapshots.tf
```
*Что делает команда:*
- выводит строку с параметром expression из ресурса snapshot-schedule — так видно, что расписание задано в коде, а не только описано в документации;
- ожидаемый результат: expression = "30 13 * * ?" — снапшоты создаются ежедневно в 13:30 UTC, это 16:30 по московскому времени;
- команда выполняется локально на рабочей машине и ничего не меняет — это только сверка кода с документацией.

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-1.png>)

**Шаг 3. Проверка восстановления из снапшота**

*Цель:*
- показать, что снапшоты пригодны не только для хранения, но и для восстановления данных;
- показать, что диск из снапшота создан и данные на нём на месте;
- диск подключается к ВМ и монтируется только для чтения (-o ro,noload) — безопасно, без риска что-то изменить.

*Действия:*
1. Создаём диск из снапшота: Compute Cloud → Snapshots → открываем снапшот загрузочного диска web-nginx2-vm со статусом READY (описание project-monitoring — по нему легко найти снапшоты политики) → «Создать диск». Заполняем форму: имя — snapshot-nginx, тип и размер — как у исходного диска, зона — ru-central1-d (та же, где живёт web-nginx2; иначе консоль не даст прикрепить диск к ВМ). Ждём статуса диска READY (1–3 минуты).

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-2.png>)

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-3.png>)

2. Останавливаем ВМ: Compute Cloud → ВМ → web-nginx2 → «Остановить». Ждём статуса Stopped.

Остановка web-nginx2 выводит его из-под балансировщика на несколько минут — сайт продолжает отвечать через web-nginx1: ALB переключает весь трафик на живой узел. Это штатное поведение, а не простой сервиса (проверено в разделе 8).

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-4.png>)

3. На вкладке «Диски и хранилища» ВМ → «Прикрепить диск» → выбираем snapshot-nginx → в поле «Название устройства» указываем vdc (можно оставить пустым — консоль подберёт имя сама) → «Подключить». «Удалить вместе с ВМ» не отмечаем. Диск появляется в списке дисков ВМ со статусом READY.

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-5.png>)

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-6.png>)

4. Запускаем ВМ: «Запустить», ждём статуса Running.

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-7.png>)

5. Проверяем содержимое через бастион: смотрим список дисков, монтируем раздел снапшота в режиме чтения и выводим содержимое:

```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 "lsblk -f; sudo mount -o ro,noload /dev/vda1 /mnt && ls -la /mnt"
```
![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-8.png>)

*Примечания к шагу:*
- имена устройств после подключения нового диска могут сместиться: в моём прогоне диск из снапшота получил имя /dev/vda, а системный диск стал /dev/vdc. Поэтому сначала lsblk — потом монтирование, вслепую не подключаем;
- ориентир: монтируем тот раздел, у которого пустая колонка MOUNTPOINT (системный всегда смонтирован в /);
- у снапшота загрузочного диска на новом диске видна полная структура разделов исходной ВМ (vda1 — корень, vda15 — EFI);
- флаг noload запрещает проигрывание журнала ext4 при монтировании: снапшот снят с работающей системы, и обычный mount -o ro мог бы выполнить записи при восстановлении журнала. С noload диск гарантированно не изменяется ни на бит;
- имя устройства (/dev/vda1 в моём прогоне) подтверждается выводом lsblk: если он покажет иное — монтируем фактическое;
- ожидаемый результат: в /mnt — полная корневая файловая система из снапшота (bin, etc, home, usr, var…), а в lsblk -f у раздела снапшота и системного раздела совпадают UUID — снапшот является побайтовой копией диска.

6. Размонтируем диск:

```bash
BASTION=89.169.134.170
ssh -J ubuntu@$BASTION ubuntu@192.168.20.32 "sudo umount /mnt"
```

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-9.png>)

**Шаг 4. Очистка тестовых ресурсов**

1. Открываем консоль: console.cloud.yandex.ru → Compute Cloud → Виртуальные машины → web-nginx2 → вкладка «Диски и хранилища».
2. Находим в списке строку с диском snapshot-nginx (создан из снапшота загрузочного диска web-nginx2-vm; сам исходный диск и data-диск не трогаем).
3. Нажимаем ⋮ → «Отсоединить» → подтверждаем в открывшемся окне. Отсоединение безопасно и на работающей ВМ: диск был отмонтирован и использовался только в режиме чтения, риск порчи данных отсутствует (в моем прогоне так и было сделано). Если строго по документации — сначала остановить ВМ, затем отсоединить.
4. Ждём, пока диск исчезнет из списка дисков ВМ (несколько секунд).

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-10.png>)

5. Переходим: Compute Cloud → Диски → находим snapshot-nginx (статус READY, ни к чему не подключён) → ⋮ → «Удалить» → подтверждаем.

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-11.png>)

6. Проверяем поиском по имени snapshot-nginx в списке дисков — ничего не найдено.
7. Убеждаемся, что web-nginx2 в статусе Running, и проводим финальную проверку живости:

```bash
ssh -J ubuntu@89.169.134.170 ubuntu@192.168.20.32 "systemctl is-active nginx && curl -s localhost -o /dev/null -w '%{http_code}\n'"
```
Результат: active и 200.

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-12.png>)

**Шаг 5. Подтверждение работы расписания**

*Цель:*
- показать, что снапшоты создаются автоматически по политике, а не вручную.

*Действия:*
В 16:30 МСК (13:30 UTC) политика daily-7d создаёт снапшоты всех дисков, включённых в расписание, включая загрузочный диск web-nginx2 и data-disk-web-nginx2.

После этого времени открываем: Compute Cloud → Snapshots.

Проверяем: после первого срабатывания расписания у каждого диска появился снапшот с описанием project-monitoring и статусом READY — всего 8 снапшотов за прогон (7 загрузочных дисков ВМ + data-диск web-nginx2), время создания совпадает с расписанием. Из-за retention_period = 168h у каждого диска в списке не больше семи снапшотов — устаревшие удаляются автоматически.

![alt text](<Screenshots/07-Backup-Snapshot/Резервное копирование 7-13.png>)

**Вывод по разделу 7.**
Политика бэкапов реализована как код: Terraform-ресурс daily-7d ежедневно в 16:30 МСК снимает снапшоты всех дисков с retention 7 дней. Прогон подтвердил и срабатывание расписания (8 снапшотов с меткой project-monitoring), и восстановление: диск из снапшота смонтирован в режиме только для чтения и показал корневую ФС с теми же UUID — побайтовую копию. Тестовые ресурсы удалены, сервис живой (active, 200).

---


## 8. Проверка отказоустойчивости (ALB)

Отказоустойчивость проверяем живым отказом: останавливаем один из двух веб-серверов за балансировщиком и убеждаемся, что сайт продолжает отвечать, а healthcheck выводит отказавший узел из ротации. Затем возвращаем ВМ в строй и фиксируем её автоматический возврат в Target Group. Ручной конфигурации не меняем ни на одном этапе — всё делают healthcheck и ALB.

**Шаг 1. Имитация отказа одного бэкенда**

*Цель:*
- показать, что при отказе одного веб-сервера сайт продолжает отвечать — трафик уходит на второй бэкенд;
- зафиксировать, что healthcheck балансировщика выводит отказавший узел из Target Group.

*Действия:*
1. Останавливаем одну из веб-ВМ: Compute Cloud → Виртуальные машины → web-nginx2 → «Остановить». Ждём статуса Stopped.

![alt text](<Screenshots/08-Failover-Alb/Отказоустойчивость 8-1.png>)

![alt text](<Screenshots/08-Failover-Alb/Отказоустойчивость 8-2.png>)

![alt text](<Screenshots/08-Failover-Alb/Отказоустойчивость 8-3.png>)

2. Через 1–2 минуты (время срабатывания healthcheck) проверяем сайт:

```bash
for i in 1 2 3 4; do curl -s -o /dev/null -w "%{http_code}\n" http://84.201.172.37/; done
```

Один запрос уходит на один бэкенд и о распределении трафика ничего не говорит. Цикл из четырёх запросов показывает, что при остановленном web-nginx2 все ответы — 200: ни одного таймаута или 502, весь трафик идёт мимо отказавшего узла.

![alt text](<Screenshots/08-Failover-Alb/Отказоустойчивость 8-4.png>)

3. Проверяем Target Group в консоли: Compute Cloud → Балансировщики → web-alb → «Проверки состояния». Цель web-nginx2 (192.168.20.32) в статусе UNHEALTHY в обеих зонах — healthcheck не проходит по выключенной ВМ, узел выведен из ротации. Цель web-nginx1 (192.168.10.31) — HEALTHY: трафик уходит на живой бэкенд.

![alt text](<Screenshots/08-Failover-Alb/Отказоустойчивость 8-5.png>)

*Вывод:* имитируется отказ одного бэкенда — healthcheck балансировщика выводит его из Target Group, и весь трафик уходит на второй веб-сервер. Пользователь сайта отказ не замечает: ошибок соединения нет, все ответы — 200.

*Зачем делаем:* это показывает живую реакцию инфраструктуры на отказ узла — балансировщик сам, без ручного вмешательства, перестраивает маршрутизацию трафика.

**Шаг 2. Восстановление**

*Цель:*
- показать, что после устранения отказа бэкенд возвращается в ротацию автоматически.

*Действия:*
1. Запускаем ВМ обратно: Compute Cloud → web-nginx2 → «Запустить». Ждём статуса Running.
2. Через 1–2 минуты проверяем сайт той же командой:
```bash
for i in 1 2 3 4; do curl -s -o /dev/null -w "%{http_code}\n" http://84.201.172.37/; done
```
*Вывод:*все ответы — 200, значит бэкенд вернулся в ротацию и снова принимает трафик.

![alt text](<Screenshots/08-Failover-Alb/Отказоустойчивость 8-6.png>)

3. Проверяем Target Group: обе цели снова HEALTHY — healthcheck вернул ВМ в ротацию без ручного изменения конфигурации, трафик распределяется на оба сервера.

![alt text](<Screenshots/08-Failover-Alb/Отказоустойчивость 8-7.png>)

*Итог:* цикл «отказ → исключение из Target Group → восстановление → возврат в ротацию» отработал без единого ручного изменения конфигурации — отказоустойчивость инфраструктуры подтверждена.

**Вывод по разделу 8:**
Отказоустойчивость ALB подтверждена живым прогоном: при остановке web-nginx2 сайт продолжал отвечать (четыре ответа 200 подряд, без ошибок и таймаутов), healthcheck за 1–2 минуты вывел отказавший узел из Target Group, а после запуска вернул его в ротацию — статус обеих целей снова HEALTHY. Весь цикл прошёл без ручных изменений конфигурации: балансировщик сам перестроил маршрутизацию трафика. Сайт выдерживает отказ одного из двух бэкендов без перерыва в обслуживании.

---


## 9. Примечания

**Прерываемые ВМ.** В процессе работы все ВМ создаются как прерываемые (минимальная конфигурация: 2 ядра 20% Intel Ice Lake, 2–4 ГБ памяти, 10 ГБ HDD). Прерываемая ВМ проработает не больше 24 часов, поэтому перед сдачей работы на проверку дипломному руководителю все ВМ переведены в режим постоянной работы.

**Безопасность.** Ключ сервисного аккаунта (Files/keys/terraform-sa-key.json), состояние Terraform (terraform.tfstate, terraform.tfstate.backup), план (plan.tfplan) и переменные (terraform.tfvars) не коммитятся в git — они перечислены в .gitignore. Пароль базы данных Zabbix хранится в открытом виде в файле group_vars/all.yml. Репозиторий публичный, поэтому этот пароль рассматривается как общедоступный: он не используется нигде, кроме учебной инфраструктуры проекта, сама база PostgreSQL не доступна из интернета (порт 5432 открыт только внутри приватной подсети VPC), а данные мониторинга не содержат персональной информации. В производственной среде такой подход недопустим — секреты шифруются через ansible-vault или выносятся в специализированное хранилище секретов.

**Воспроизведение с нуля:**

```bash
cd Files/terraform
terraform init
terraform plan -out plan.tfplan
terraform apply "plan.tfplan"

cd ../ansible
ansible-galaxy collection install community.postgresql
ansible-playbook nginx.yml -i inventory/hosts.ini
ansible-playbook zabbix-server.yml -i inventory/hosts.ini
ansible-playbook zabbix-frontend.yml -i inventory/hosts.ini
ansible-playbook zabbix-agent.yml -i inventory/hosts.ini
ansible-playbook data-disk.yml -i inventory/hosts.ini
ansible-playbook elk.yml -i inventory/hosts.ini
ansible-playbook filebeat-playbook.yml -i inventory/hosts.ini
```

После плейбуков остаются два ручных шага в веб-интерфейсах: регистрация хостов в Zabbix (раздел 4, шаг 7) и создание data view в Kibana (раздел 5, шаг 10).

**Структура репозитория:**

```txt
├── Files/                              # весь проект
│   ├── ansible/                        # плейбуки и конфигурация Ansible
│   │   ├── ansible.cfg                 # настройки Ansible (SSH через бастион)
│   │   ├── nginx.yml                   # установка nginx и деплой сайта
│   │   ├── data-disk.yml               # подключение и разметка data-диска web-nginx2 (/data)
│   │   ├── elk.yml                     # развёртывание ELK-стека (Docker на ВМ elk)
│   │   ├── zabbix-server.yml           # Zabbix Server + PostgreSQL
│   │   ├── zabbix-frontend.yml         # веб-интерфейс Zabbix
│   │   ├── zabbix-agent.yml            # агенты на все ВМ
│   │   ├── filebeat-playbook.yml       # filebeat на веб-серверах
│   │   ├── index.html.j2               # шаблон главной страницы сайта
│   │   ├── images/                     # статика для сайта (деплоится на nginx)
│   │   ├── group_vars/
│   │   │   └── all.yml                 # общие переменные плейбуков
│   │   ├── inventory/
│   │   │   └── hosts.ini               # инвентарь на FQDN .ru-central1.internal
│   │   ├── roles/
│   │   │   └── filebeat/
│   │   │       ├── handlers/
│   │   │       │   └── main.yml
│   │   │       ├── tasks/
│   │   │       │   └── main.yml
│   │   │       └── templates/
│   │   │           └── filebeat.yml.j2
│   │   └── templates/                  # шаблоны конфигов (zabbix_agent2.conf.j2, zabbix.conf.php.j2)
│   ├── ELK/                            # Docker-контейнеры Elasticsearch и Kibana
│   │   ├── docker-compose-elasticsearch.yml
│   │   └── docker-compose-kibana.yml
│   ├── keys/                           # TLS-сертификат, приватный ключ и ключ SA (не публикуется, см. .gitignore)
│   └── terraform/                      # инфраструктура как код
│       ├── providers.tf                # провайдер yandex
│       ├── variables.tf                # переменные
│       ├── terraform.tfvars.example    # шаблон переменных: скопируйте в terraform.tfvars и заполните
│       ├── network.tf                  # VPC, подсети, NAT-шлюз
│       ├── static_ips.tf               # резервирование публичных IP-адресов
│       ├── security-groups.tf          # правила SG всех сервисов
│       ├── instances.tf                # все 7 ВМ
│       ├── disks.tf                    # data-диск для web-nginx2
│       ├── alb.tf                      # балансировщик ALB, группа бэкендов, HTTP-роутер
│       ├── dns.tf                      # DNS-зона и A-записи
│       ├── snapshots.tf                # политика ежедневных снапшотов
│       ├── outputs.tf                  # IP-адреса ключевых сервисов
│       ├── outputs.txt                 # выгрузка outputs для Ansible
│       └── .terraform.lock.hcl         # зафиксированные версии провайдеров
├── README.md                           # этот файл
└── Screenshots/                        # скриншоты работы инфраструктуры (графики, дашборды, консоль)
    ├── 01-Task/                        # задание и постановка задачи
    ├── 02-Infrastructure-Terraform/    # применение Terraform: ресурсы в Yandex Cloud
    ├── 03-Site-Nginx/                  # деплой сайта через Ansible, работа nginx
    ├── 04-Monitoring-Zabbix/           # мониторинг: дашборды, графики, триггеры Zabbix
    ├── 05-Logs-Elk/                    # централизованные логи: Kibana, дашборды ELK
    ├── 06-Network/                     # сеть: VPC, подсети, security groups
    ├── 07-Backup-Snapshot/             # резервное копирование: снапшоты дисков
    └── 08-Failover-Alb/                # отказоустойчивость: работа ALB при сбоях

Не публикуется (в .gitignore):
- terraform/terraform.tfvars            # реальные cloud_id, folder_id
- keys/                                 # TLS-сертификат, приватный ключ и ключ сервисного аккаунта
- terraform/plan.tfplan                 # бинарный план terraform plan
- terraform/.terraform/                 # кэш провайдеров
- terraform.tfstate, *.backup           # state Terraform
```

## 10. Заключение

Работа выполнена полностью: отказоустойчивая инфраструктура для сайта развёрнута и проверена живыми прогонами — от кода Terraform до демонстрации автоматического закрытия инцидента.

**Инфраструктура.** Семь ВМ в двух зонах доступности (ru-central1-a и ru-central1-d) описаны кодом Terraform и поднимаются одной командой `terraform apply` из одного репозитория: сеть с публичными и приватными подсетями, семь групп безопасности по ролям сервисов, ALB с TLS-терминированием на импортированном сертификате, DNS-зона домена isp-vm.ru с A-записями на балансировщик, NAT-шлюз и политика ежедневных снапшотов с retention 7 дней. Публичные IP созданы Terraform-ресурсами и подтверждены в state — инфраструктура воспроизводима с нуля без ручных действий в консоли.

**Сайт.** Nginx развёрнут на двух веб-серверах в разных зонах плейбуком Ansible через бастион; data-диск web-nginx2 размечен и смонтирован в /data. Идентичность ВМ подтверждена контрольными суммами, плейбуки идемпотентны. Сайт отвечает по https://isp-vm.ru с валидным сертификатом — ответ 200 с заголовком server: ycalb подтверждает полную цепочку «интернет → ALB → бэкенды».

**Мониторинг.** Zabbix Server с PostgreSQL в приватной подсети, фронтенд в публичной, агенты Zabbix 2 на всех семи ВМ. Дашборд USE monitoring закрывает все три оси модели: утилизация (CPU, память, диски, сеть, nginx), насыщенность (load average), ошибки (доступность агентов, активные проблемы, dropped connections). Пороги на графиках откалиброваны под триггеры. Живой прогон подтвердил полный жизненный цикл инцидента: нагрузка CPU на web-nginx2 → срабатывание триггера «CPU > 90% for 5m» → автоматическое разрешение проблемы после снятия нагрузки — без ручного вмешательства на любом этапе.

**Логи.** Централизованный сбор: Elasticsearch и Kibana в Docker (Elastic 8.19.25), Filebeat на обеих веб-ВМ. Доступ ограничен Security Groups — Elasticsearch (9200) открыт только Kibana и веб-серверам, Kibana (5601) — только через SSH-туннель с бастиона. Конвейер подтверждён живым прогоном: запрос → nginx → лог-файл → Filebeat → Elasticsearch → Kibana — и для успешного трафика (29 779 документов в индексе filebeat-8.19.25), и для ошибок: 404-запросы, сгенерированные на обеих веб-ВМ, дошли до Discover — три записи, три пика на гистограмме. Статус индекса yellow — норма для одноузлового кластера: primary-шарды на месте, реплике негде разместиться.

**Сеть.** Единая VPC: две публичные и две приватные подсети в двух зонах доступности, NAT-шлюз для исходящего трафика приватных ВМ, семь специализированных групп безопасности. Изоляция доказана проверками: все семь ВМ управляемы по SSH только через бастион (ProxyJump), прямые подключения к приватному контуру завершаются таймаутом, исходящий трафик приватных узлов выходит через NAT. Внешняя поверхность атаки — три точки: SSH бастиона (22), HTTP/HTTPS балансировщика (80/443) и Zabbix UI (80); доступ между сервисами разрешён по ссылкам на группы безопасности.

**Резервное копирование.** Политика daily-7d ежедневно в 16:30 МСК снимает снапшоты всех дисков (8 снапшотов за прогон: 7 загрузочных + data-диск) с retention 7 дней и автоматической очисткой устаревших. Восстановление проверено практикой: диск, созданный из снапшота, смонтирован в режиме только для чтения с флагом noload и показал корневую файловую систему с теми же UUID — побайтовую копию. Тестовые ресурсы удалены, сервис подтверждён живым (active, 200).

**Отказоустойчивость.** Цикл «отказ → исключение из ротации → восстановление → возврат» отработал без единого ручного изменения конфигурации: при остановке web-nginx2 сайт продолжал отвечать (четыре ответа 200 подряд, без таймаутов и 502), healthcheck за 1–2 минуты вывел отказавший узел из Target Group, а после запуска вернул его в ротацию — обе цели снова HEALTHY. Сайт выдерживает отказ одного из двух бэкендов без перерыва в обслуживании.

**Итог.** Все требования задачи закрыты: отказоустойчивый сайт на двух зонах доступности за балансировщиком, полный конвейер наблюдаемости (метрики Zabbix + логи ELK) с продемонстрированным автоматическим циклом инцидента, бэкапы как код с проверенным восстановлением и минимальная внешняя поверхность атаки с единственной точкой SSH-доступа. Инфраструктура описана кодом (Terraform + Ansible), идемпотентна и воспроизводима с нуля из одного репозитория.

## 11. Использованные файлы по разделам

### Раздел 2. Инфраструктура (Terraform)

В этом разделе использовались:
- [providers.tf](Files/terraform/providers.tf) — провайдер yandex-cloud/yandex;
- [variables.tf](Files/terraform/variables.tf) — переменные проекта;
- [terraform.tfvars.example](Files/terraform/terraform.tfvars.example) — шаблон переменных для запуска;
- [network.tf](Files/terraform/network.tf) — VPC, подсети, NAT-шлюз;
- [static_ips.tf](Files/terraform/static_ips.tf) — резервирование публичных IP;
- [instances.tf](Files/terraform/instances.tf) — ВМ;
- [disks.tf](Files/terraform/disks.tf) — data-диск web-nginx2;
- [security-groups.tf](Files/terraform/security-groups.tf) — группы безопасности;
- [alb.tf](Files/terraform/alb.tf) — балансировщик, HTTP-роутер, TLS-сертификат;
- [dns.tf](Files/terraform/dns.tf) — DNS-зона и A-записи;
- [snapshots.tf](Files/terraform/snapshots.tf) — политика снапшотов;
- [outputs.tf](Files/terraform/outputs.tf) и [outputs.txt](Files/terraform/outputs.txt) — выходные значения

### Раздел 3. Сайт (Ansible)

В этом разделе использовались:
- [ansible.cfg](Files/ansible/ansible.cfg) — настройки SSH через бастион;
- [hosts.ini](Files/ansible/inventory/hosts.ini) — инвентарь на FQDN с ProxyJump;
- [nginx.yml](Files/ansible/nginx.yml) — установка nginx и деплой сайта;
- [index.html.j2](Files/ansible/index.html.j2) — шаблон главной страницы;
- [images/](Files/ansible/images) — статика сайта (img1–img4.jpg);
- [data-disk.yml](Files/ansible/data-disk.yml) — разметка data-диска web-nginx2.

### Раздел 4. Мониторинг (Zabbix)

В этом разделе использовались:
- [zabbix-server.yml](Files/ansible/zabbix-server.yml) — Zabbix Server + PostgreSQL;
- [zabbix-frontend.yml](Files/ansible/zabbix-frontend.yml) — веб-интерфейс Zabbix;
- [zabbix-agent.yml](Files/ansible/zabbix-agent.yml) — агенты на все ВМ;
- [templates/zabbix_agent2.conf.j2](Files/ansible/templates/zabbix_agent2.conf.j2) — конфиг агента;
- [templates/zabbix.conf.php.j2](Files/ansible/templates/zabbix.conf.php.j2) — конфиг frontend → БД;
- [all.yml](Files/ansible/group_vars/all.yml) — общие переменные плейбуков.

### Раздел 5. Логи (ELK)

В этом разделе использовались:
- [elk.yml](Files/ansible/elk.yml) — развёртывание Elasticsearch и Kibana в Docker;
- [docker-compose-elasticsearch.yml](Files/ELK/docker-compose-elasticsearch.yml) — контейнер Elasticsearch 8.19.25;
- [docker-compose-kibana.yml](Files/ELK/docker-compose-kibana.yml) — контейнер Kibana 8.19.25;
- [filebeat-playbook.yml](Files/ansible/filebeat-playbook.yml) — установка Filebeat на веб-серверы;
- [filebeat.yml.j2](Files/ansible/roles/filebeat/templates/filebeat.yml.j2) — роль Filebeat: tasks, handlers,

### Раздел 6. Сеть (Yandex Cloud VPC + Terraform)

В этом разделе использовались:
- [network.tf](Files/terraform/network.tf) — VPC, подсети, NAT-шлюз (см. Раздел 2);
- [security-groups.tf](Files/terraform/security-groups.tf) — правила всех групп безопасности (см. Раздел 2);
- [hosts.ini](Files/ansible/inventory/hosts.ini) — инвентарь с ProxyJump (см. Раздел 3).

### Раздел 7. Резервное копирование (Terraform + Yandex Cloud)

В этом разделе использовались:
- [snapshots.tf](Files/terraform/snapshots.tf) — политика daily-7d (см. Раздел 2).

### Раздел 9. Примечания

В этом разделе использовались:
- `keys/` — TLS-сертификат, приватный ключ, ключ сервисного аккаунта (не публикуется);
- `terraform.tfvars`, `plan.tfplan`, `terraform.tfstate` — не публикуются (`.gitignore`).
