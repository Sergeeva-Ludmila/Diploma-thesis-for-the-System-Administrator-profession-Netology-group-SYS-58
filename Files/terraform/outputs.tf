# --- Публичный IP балансера (первая зона) ---

output "alb_public_ip" {
  description = "Публичный IP балансера (первая зона)"
  value       = yandex_alb_load_balancer.web-alb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}

# --- Публичные IP балансера по зонам (для DNS с двумя A-записями) ---

output "alb_public_ips" {
  description = "Публичные IP балансера по зонам"
  value = [
    for ep in yandex_alb_load_balancer.web-alb.listener[0].endpoint :
    ep.address[0].external_ipv4_address[0].address
  ]
}

# --- Публичный IP бастиона (точка входа по SSH) ---

output "bastion_public_ip" {
  description = "Публичный IP бастиона (точка входа по SSH)"
  value       = yandex_compute_instance.vm["bastion"].network_interface[0].nat_ip_address
}

# --- Внутренние IP приватных ВМ (для Ansible - inventory) ---

output "private_vm_ips" {
  description = "Внутренние IP приватных ВМ (kibana не входит: у неё nat=true, вход закрыт SG — доступ только от бастиона)"
  value = {
    for name, vm in yandex_compute_instance.vm :
    name => vm.network_interface[0].ip_address
    if !vm.network_interface[0].nat
  }
}
