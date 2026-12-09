# --- Bastion ---

resource "yandex_vpc_security_group" "sg-bastion" {
  name        = "sg-bastion"
  network_id  = yandex_vpc_network.network-monitoring.id
  description = "Правила для бастион-хоста"

  ingress {
    protocol       = "TCP"
    description    = "SSH снаружи"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 22
  }

  egress {
    protocol       = "ANY"
    description    = "Разрешаем исходящий трафик"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- ALB ---

resource "yandex_vpc_security_group" "sg-alb" {
  name        = "sg-alb"
  network_id  = yandex_vpc_network.network-monitoring.id
  description = "Правила для Application Load Balancer"

  ingress {
    protocol       = "TCP"
    description    = "HTTP снаружи"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  ingress {
    protocol       = "TCP"
    description    = "HTTPS снаружи"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 443
  }

  egress {
    protocol       = "ANY"
    description    = "Трафик до таргетов и healthcheck-агентов"
    v4_cidr_blocks = ["192.168.0.0/16"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- web-servers ---

resource "yandex_vpc_security_group" "sg-web" {
  name        = "sg-web"
  network_id  = yandex_vpc_network.network-monitoring.id
  description = "Правила для веб-серверов"

  ingress {
    protocol          = "TCP"
    description       = "HTTP от ALB"
    security_group_id = yandex_vpc_security_group.sg-alb.id
    port              = 80
  }

  ingress {
    protocol          = "TCP"
    description       = "SSH от бастиона"
    security_group_id = yandex_vpc_security_group.sg-bastion.id
    port              = 22
  }

  ingress {
    protocol          = "TCP"
    description       = "Zabbix agent (ответ на запрос сервера)"
    security_group_id = yandex_vpc_security_group.sg-zabbix-server.id
    port              = 10050
  }

  egress {
    protocol       = "ANY"
    description    = "Разрешаем исходящий трафик"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- Elasticsearch ---

resource "yandex_vpc_security_group" "sg-elk" {
  name        = "sg-elk"
  network_id  = yandex_vpc_network.network-monitoring.id
  description = "Правила для Elasticsearch"

  ingress {
    protocol       = "TCP"
    description    = "Elasticsearch API из приватной сети"
    v4_cidr_blocks = ["192.168.0.0/16"]
    port           = 9200
  }

  ingress {
    protocol       = "TCP"
    description    = "Elasticsearch transport из приватной сети"
    v4_cidr_blocks = ["192.168.0.0/16"]
    port           = 9300
  }

  ingress {
    protocol          = "TCP"
    description       = "SSH от бастиона"
    security_group_id = yandex_vpc_security_group.sg-bastion.id
    port              = 22
  }

  egress {
    protocol       = "ANY"
    description    = "Разрешаем исходящий трафик"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- Kibana ---

resource "yandex_vpc_security_group" "sg-kibana" {
  name        = "sg-kibana"
  network_id  = yandex_vpc_network.network-monitoring.id
  description = "Правила для Kibana"

  ingress {
    protocol          = "TCP"
    description       = "Kibana UI от бастиона"
    security_group_id = yandex_vpc_security_group.sg-bastion.id
    port              = 5601
  }

  ingress {
    protocol          = "TCP"
    description       = "SSH от бастиона"
    security_group_id = yandex_vpc_security_group.sg-bastion.id
    port              = 22
  }

  egress {
    protocol       = "ANY"
    description    = "Разрешаем исходящий трафик"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- Zabbix-server ---

resource "yandex_vpc_security_group" "sg-zabbix-server" {
  name        = "sg-zabbix-server"
  network_id  = yandex_vpc_network.network-monitoring.id
  description = "Правила для Zabbix-сервера"

  ingress {
    protocol          = "TCP"
    description       = "Zabbix frontend к серверу (трапы и UI-запросы)"
    security_group_id = yandex_vpc_security_group.sg-zabbix-frontend.id
    port              = 10051
  }

  ingress {
    protocol       = "TCP"
    description    = "PostgreSQL до Managed-кластера и внутренние связи"
    v4_cidr_blocks = ["192.168.0.0/16"]
    port           = 5432
  }

  ingress {
    protocol          = "TCP"
    description       = "SSH от бастиона"
    security_group_id = yandex_vpc_security_group.sg-bastion.id
    port              = 22
  }

  egress {
    protocol       = "ANY"
    description    = "Разрешаем исходящий трафик"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- Zabbix-frontend ---

resource "yandex_vpc_security_group" "sg-zabbix-frontend" {
  name        = "sg-zabbix-frontend"
  network_id  = yandex_vpc_network.network-monitoring.id
  description = "Правила для Zabbix-frontend"

  ingress {
    protocol       = "TCP"
    description    = "Zabbix UI снаружи"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  ingress {
    protocol          = "TCP"
    description       = "SSH от бастиона"
    security_group_id = yandex_vpc_security_group.sg-bastion.id
    port              = 22
  }

  egress {
    protocol       = "ANY"
    description    = "Разрешаем исходящий трафик"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}
