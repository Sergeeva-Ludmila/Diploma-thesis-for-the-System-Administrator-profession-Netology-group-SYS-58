# --- Схема размещения ВМ ---

# bastion-vm, zabbix-frontend-vm, kibana-vm — публичная подсеть a (nat = true)
# web-nginx1-vm, zabbix-server-vm           — приватная подсеть a (nat = false)
# web-nginx2-vm, elk-vm                     — приватная подсеть d (nat = false)

locals {
  vms = {
    bastion = {
      subnet_id = yandex_vpc_subnet.public-subnet.id
      ip        = "192.168.0.20"
      nat       = true
      cores     = 2
      memory    = 2
      disk      = 10
    }
    zabbix-frontend = {
      subnet_id = yandex_vpc_subnet.public-subnet.id
      ip        = "192.168.0.30"
      nat       = true
      cores     = 2
      memory    = 4
      disk      = 10
    }
    kibana = {
      subnet_id = yandex_vpc_subnet.public-subnet.id
      ip        = "192.168.0.40"
      nat       = true
      cores     = 2
      memory    = 4
      disk      = 10
    }
    web-nginx1 = {
      subnet_id = yandex_vpc_subnet.private-subnet-a.id
      ip        = "192.168.10.31"
      nat       = false
      cores     = 2
      memory    = 2
      disk      = 10
    }
    zabbix-server = {
      subnet_id = yandex_vpc_subnet.private-subnet-a.id
      ip        = "192.168.10.50"
      nat       = false
      cores     = 2
      memory    = 4
      disk      = 20
    }
    web-nginx2 = {
      subnet_id = yandex_vpc_subnet.private-subnet-d.id
      ip        = "192.168.20.32"
      nat       = false
      cores     = 2
      memory    = 2
      disk      = 10
    }
    elk = {
      subnet_id = yandex_vpc_subnet.private-subnet-d.id
      ip        = "192.168.20.40"
      nat       = false
      cores     = 2
      memory    = 8
      disk      = 30
    }
  }

  # Зарезервированные статические IP для публичных ВМ
  public_ips = {
    bastion         = yandex_vpc_address.bastion_public_ip.external_ipv4_address[0].address
    zabbix-frontend = yandex_vpc_address.zabbix_public_ip.external_ipv4_address[0].address
    kibana          = yandex_vpc_address.kibana_public_ip.external_ipv4_address[0].address
  }
}

# --- ВМ ---

resource "yandex_compute_instance" "vm" {
  for_each = local.vms

  name        = "${each.key}-vm"
  hostname    = "${each.key}-vm"
  zone        = contains(["web-nginx2", "elk"], each.key) ? var.zone_d : var.zone
  platform_id = "standard-v3"

  resources {
    cores         = each.value.cores
    memory        = each.value.memory
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.image_id
      size     = each.value.disk
      type     = "network-hdd"
    }
  }

  scheduling_policy {
    preemptible = var.preemptible
  }

  network_interface {
    subnet_id      = each.value.subnet_id
    ip_address     = each.value.ip
    nat            = each.value.nat
    nat_ip_address = lookup(local.public_ips, each.key, null)
  }

  metadata = {
    ssh-keys           = "ubuntu:${file(var.ssh_pub_key)}"
    serial-port-enable = "1"
  }
}

# --- Образ: берём свежий из семейства ---

data "yandex_compute_image" "ubuntu" {
  family = var.image_family
}
