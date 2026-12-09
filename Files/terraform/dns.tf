# --- DNS-зона ---

# NS- и SOA-записи зона создаёт автоматически; делегирование домена настраивается у регистратора.

resource "yandex_dns_zone" "public" {
  name        = var.dns_zone_name
  zone        = var.dns_zone # например "isp-vm.ru."
  description = "Публичная DNS-зона домена isp-vm.ru"
  public      = true
}

# --- A-запись домена на публичный IP балансера ---

resource "yandex_dns_recordset" "root" {
  zone_id = yandex_dns_zone.public.id
  name    = "@"
  type    = "A"
  ttl     = 300
  data    = [yandex_alb_load_balancer.web-alb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address]
}

# --- A-запись www на публичный IP балансера ---

resource "yandex_dns_recordset" "www" {
  zone_id = yandex_dns_zone.public.id
  name    = "www"
  type    = "A"
  ttl     = 300
  data    = [yandex_alb_load_balancer.web-alb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address]
}
