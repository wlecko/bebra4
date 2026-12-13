output "alb_ip" {
  value = yandex_alb_load_balancer.alb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}

output "bastion_public_ip" {
  value = yandex_compute_instance.bastion.network_interface[0].nat_ip_address
}

output "bastion_internal_ip" {
  value = yandex_compute_instance.bastion.network_interface[0].ip_address
}

output "vm1_ip" {
  value = yandex_compute_instance.backend[0].network_interface[0].ip_address
}

output "vm2_ip" {
  value = yandex_compute_instance.backend[1].network_interface[0].ip_address
}

output "subnet_cidr" {
  value = var.subnet_cidr
}
