# --- Yandex Cloud: идентификация ---

variable "cloud_id" {
  description = "ID облака Yandex Cloud"
  type        = string
}

variable "folder_id" {
  description = "ID каталога Yandex Cloud"
  type        = string
}

# --- Зоны доступности ---

variable "zone" {
  description = "Основная зона доступности"
  type        = string
  default     = "ru-central1-a"
}

variable "zone_d" {
  description = "Вторая зона доступности (вторая веб-машина и её подсеть)"
  type        = string
  default     = "ru-central1-d"
}
# --- ВМ ---

variable "image_family" {
  description = "Семейство образов для ВМ"
  type        = string
  default     = "ubuntu-2204-lts"
}

variable "preemptible" {
  description = "Прерываемые ВМ (true — разработка, false — перед сдачей)"
  type        = bool
  default     = true
}

# --- SSH и ключи ---

variable "ssh_pub_key" {
  description = "Путь к публичному SSH-ключу для ВМ"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

# Ключ сервисного аккаунта Terraform. Приватные файлы (ключи, сертификаты)
# не хранятся в git — лежат рядом в ../keys/ и закрыты .gitignore.

variable "sa_key_file" {
  description = "Путь к ключу сервисного аккаунта"
  type        = string
  default     = "../keys/terraform-sa-key.json"
}

# TLS-сертификат для HTTPS на nginx. fullchain — это сертификат сайта
# плюс цепочка промежуточных CA (то, что отдаёт Let's Encrypt).

variable "cert_fullchain" {
  description = "Путь к fullchain-сертификату (сертификат + цепочка CA)"
  type        = string
  default     = "../keys/fullchain.pem"
}

variable "cert_privkey" {
  description = "Путь к приватному ключу сертификата"
  type        = string
  default     = "../keys/privkey.pem"
}


# --- DNS ---

variable "dns_zone_name" {
  description = "Имя DNS-зоны в Yandex Cloud"
  type        = string
  default     = "site-zone"
}
# Формат требует точку на конце (FQDN), отсюда ".ru." в значении.

variable "dns_zone" {
  description = "DNS-зона (доменное имя с точкой на конце)"
  type        = string
  default     = "isp-vm.ru."
}
