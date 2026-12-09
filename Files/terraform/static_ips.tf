# Публичный статический IP для bastion-хоста.
# Единственная точка входа по SSH во всю инфраструктуру.

resource "yandex_vpc_address" "bastion_public_ip" {
  name                = "bastion-public-ip"
  deletion_protection = true
  external_ipv4_address {
    zone_id = "ru-central1-a"
  }
}
# Публичный статический IP для zabbix-frontend(веб-интерфейс Zabbix).
# Открывается наружу только порт 80/443, SSH — через bastion.

resource "yandex_vpc_address" "zabbix_public_ip" {
  name                = "zabbix-frontend-public-ip"
  deletion_protection = true
  external_ipv4_address {
    zone_id = "ru-central1-a"
  }
}

# Публичный статический IP для Kibana (веб-интерфейс логов).
# Доступ к UI — только через SSH-туннель с bastion.

resource "yandex_vpc_address" "kibana_public_ip" {
  name                = "kibana-public-ip"
  deletion_protection = true
  external_ipv4_address {
    zone_id = "ru-central1-a"
  }
}

# Публичный статический IP для Application Load Balancer.
# Принимает трафик пользователей (80/443) и распределяет его на web-nginx1/2.

resource "yandex_vpc_address" "alb_public_ip" {
  name                = "alb-public-ip"
  deletion_protection = true
  external_ipv4_address {
    zone_id = "ru-central1-a"
  }
}
