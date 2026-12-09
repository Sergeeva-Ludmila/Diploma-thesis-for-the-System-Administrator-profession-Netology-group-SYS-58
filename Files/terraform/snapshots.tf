resource "yandex_compute_snapshot_schedule" "daily-7d" {
  name        = "daily-7d"
  description = "Ежедневный снапшот всех дисков, хранение 7 дней"

  schedule_policy {
    expression = "30 13 * * ?" # 13:30 UTC = 16:30 МСК
  }

  retention_period = "168h"

  snapshot_spec {
    description = "project-monitoring"
  }

  disk_ids = concat(
    [for vm in yandex_compute_instance.vm : vm.boot_disk[0].disk_id],
    [yandex_compute_disk.data-disk-web-nginx2.id]
  )
}
