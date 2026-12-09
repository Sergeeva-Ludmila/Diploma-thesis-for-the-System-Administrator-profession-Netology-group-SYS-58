# --- Data-диск для web-nginx2-vm ---

resource "yandex_compute_disk" "data-disk-web-nginx2" {
  name        = "data-disk-web-nginx2"
  description = "Data-диск web-nginx2-vm"
  size        = 10
  type        = "network-hdd"
  zone        = var.zone_d     # зона диска должна совпадать с зоной ВМ
}
