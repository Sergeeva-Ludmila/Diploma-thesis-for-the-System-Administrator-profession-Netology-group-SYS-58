# --- Сеть ---

resource "yandex_vpc_network" "network-monitoring" {
  name = "network-monitoring"
}

# --- NAT-шлюз: выход в интернет для приватных подсетей ---

resource "yandex_vpc_gateway" "nat-gateway" {
  name = "nat-gateway"

  shared_egress_gateway {}
}

# --- Роут-таблица: весь трафик приватных подсетей через NAT-шлюз ---

resource "yandex_vpc_route_table" "private-routes" {
  name       = "private-routes"
  network_id = yandex_vpc_network.network-monitoring.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat-gateway.id
  }
}

# --- Подсеть публичная, зона a (бастион, zabbix-frontend, kibana, ALB) ---

resource "yandex_vpc_subnet" "public-subnet" {
  name           = "public-subnet"
  zone           = var.zone
  network_id     = yandex_vpc_network.network-monitoring.id
  v4_cidr_blocks = ["192.168.0.0/24"]
}

# --- Подсеть публичная, зона d (вторая точка ALB) ---

resource "yandex_vpc_subnet" "public-subnet-d" {
  name           = "public-subnet-d"
  zone           = var.zone_d
  network_id     = yandex_vpc_network.network-monitoring.id
  v4_cidr_blocks = ["192.168.30.0/24"]
}

# --- Подсеть приватная, зона a (web-nginx1, zabbix-server) ---

resource "yandex_vpc_subnet" "private-subnet-a" {
  name           = "private-subnet-a"
  zone           = var.zone
  network_id     = yandex_vpc_network.network-monitoring.id
  v4_cidr_blocks = ["192.168.10.0/24"]
  route_table_id = yandex_vpc_route_table.private-routes.id
}

# --- Подсеть приватная, зона d (web-nginx2, elk) ---

resource "yandex_vpc_subnet" "private-subnet-d" {
  name           = "private-subnet-d"
  zone           = var.zone_d
  network_id     = yandex_vpc_network.network-monitoring.id
  v4_cidr_blocks = ["192.168.20.0/24"]
  route_table_id = yandex_vpc_route_table.private-routes.id
}
