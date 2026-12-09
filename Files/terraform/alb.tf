# --- Target Group: веб-серверы nginx ---

resource "yandex_alb_target_group" "web-tg" {
  name = "web-target-group"

  target {
    subnet_id  = yandex_vpc_subnet.private-subnet-a.id
    ip_address = "192.168.10.31" # web-nginx1-vm
  }

  target {
    subnet_id  = yandex_vpc_subnet.private-subnet-d.id
    ip_address = "192.168.20.32" # web-nginx2-vm
  }
}

# --- Backend Group: оба сервера в одном бэкенде, healthcheck по /---

resource "yandex_alb_backend_group" "web-bg" {
  name = "web-backend-group"

  http_backend {
    name             = "web-backend"
    port             = 80
    weight           = 1
    target_group_ids = [yandex_alb_target_group.web-tg.id]

    load_balancing_config {
      panic_threshold = 0 # полностью отключает режим паники
    }

    healthcheck {
      timeout             = "2s"
      interval            = "5s"
      healthy_threshold   = 3
      unhealthy_threshold = 2

      http_healthcheck {
        path = "/"
      }
    }
  }
}

# --- HTTP Router ---

resource "yandex_alb_http_router" "web-router" {
  name = "web-router"
}

# --- Virtual Host: проксирует всё на backend ---

resource "yandex_alb_virtual_host" "web-vh" {
  name           = "web-virtual-host"
  http_router_id = yandex_alb_http_router.web-router.id

  route {
    name = "web-route"

    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web-bg.id
        timeout          = "30s"
      }
    }
  }
}

# --- Свой TLS-сертификат из файлов (cert_fullchain / cert_privkey) ---

resource "yandex_cm_certificate" "web-cert" {
  name        = "web-cert"
  description = "Импортированный TLS-сертификат для ALB"

  self_managed {
    certificate = file(var.cert_fullchain)
    private_key = file(var.cert_privkey)
  }
}

# --- Балансировщик: два listener, две зоны (a и d) ---

resource "yandex_alb_load_balancer" "web-alb" {
  name               = "web-alb"
  network_id         = yandex_vpc_network.network-monitoring.id
  security_group_ids = [yandex_vpc_security_group.sg-alb.id]

  allocation_policy {
    location {
      zone_id   = var.zone
      subnet_id = yandex_vpc_subnet.public-subnet.id
    }
    location {
      zone_id   = var.zone_d
      subnet_id = yandex_vpc_subnet.public-subnet-d.id
    }
  }

  listener {
    name = "https-listener"
    endpoint {
      address {
        external_ipv4_address {
          address = yandex_vpc_address.alb_public_ip.external_ipv4_address[0].address
        }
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

  listener {
    name = "http-listener"
    endpoint {
      address {
        external_ipv4_address {
          address = yandex_vpc_address.alb_public_ip.external_ipv4_address[0].address
        }
      }
      ports = [80]
    }
    http {
      handler {
        http_router_id = yandex_alb_http_router.web-router.id
      }
    }
  }
}
