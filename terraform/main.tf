terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
  required_version = ">= 1.3"
}

provider "yandex" {
  # Токен берётся из переменной окружения YC_TOKEN
  cloud_id  = var.cloud_id
  folder_id = var.folder_id
  zone      = var.zone
}

# ---------- Уровень 6: сеть и подсеть ----------

resource "yandex_vpc_network" "net" {
  name = "hw4-net"
}

resource "yandex_vpc_subnet" "subnet" {
  name           = "hw4-subnet"
  zone           = var.zone
  network_id     = yandex_vpc_network.net.id
  v4_cidr_blocks = [var.subnet_cidr]
}

# ---------- Группы безопасности ----------

# Тестовая ВМ: SSH только с моего адреса
resource "yandex_vpc_security_group" "bastion" {
  name       = "hw4-sg-bastion"
  network_id = yandex_vpc_network.net.id

  ingress {
    description    = "SSH from my IP"
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# Балансировщик: HTTP из интернета и проверки состояния самого ALB
resource "yandex_vpc_security_group" "alb" {
  name       = "hw4-sg-alb"
  network_id = yandex_vpc_network.net.id

  ingress {
    description    = "HTTP from internet"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description       = "ALB node healthchecks"
    protocol          = "TCP"
    port              = 30080
    predefined_target = "loadbalancer_healthchecks"
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# Backend-ВМ: порт приложения только от балансировщика
resource "yandex_vpc_security_group" "backend" {
  name       = "hw4-sg-backend"
  network_id = yandex_vpc_network.net.id

  ingress {
    description       = "App port only from ALB"
    protocol          = "TCP"
    port              = 8080
    security_group_id = yandex_vpc_security_group.alb.id
  }

  ingress {
    description       = "SSH only from bastion"
    protocol          = "TCP"
    port              = 22
    security_group_id = yandex_vpc_security_group.bastion.id
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# ---------- ВМ ----------

data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2404-lts"
}

locals {
  ssh_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

resource "yandex_compute_instance" "bastion" {
  name        = "hw4-bastion"
  hostname    = "hw4-bastion"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-ssd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.subnet.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.bastion.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${local.ssh_key}"
  }

  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }
}

resource "yandex_compute_instance" "backend" {
  count       = 2
  name        = "vm-${count.index + 1}"
  hostname    = "vm-${count.index + 1}"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.subnet.id
    nat                = false # публичного IP нет
    security_group_ids = [yandex_vpc_security_group.backend.id]
  }

  metadata = {
    user-data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
      ssh_key    = local.ssh_key
      name       = "vm-${count.index + 1}"
      server_b64 = base64encode(file("${path.module}/server.py"))
    })
  }

  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }
}

# ---------- Уровень 8: Application Load Balancer ----------

resource "yandex_alb_target_group" "tg" {
  name = "hw4-target-group"

  dynamic "target" {
    for_each = yandex_compute_instance.backend
    content {
      subnet_id  = yandex_vpc_subnet.subnet.id
      ip_address = target.value.network_interface[0].ip_address
    }
  }
}

resource "yandex_alb_backend_group" "bg" {
  name = "hw4-backend-group"

  http_backend {
    name             = "web"
    port             = 8080
    weight           = 1
    target_group_ids = [yandex_alb_target_group.tg.id]

    load_balancing_config {
      mode = "ROUND_ROBIN"
    }

    healthcheck {
      interval            = "2s"
      timeout             = "1s"
      healthy_threshold   = 2
      unhealthy_threshold = 2

      http_healthcheck {
        path = "/health"
      }
    }
  }
}

resource "yandex_alb_http_router" "router" {
  name = "hw4-router"
}

resource "yandex_alb_virtual_host" "vhost" {
  name           = "hw4-vhost"
  http_router_id = yandex_alb_http_router.router.id

  route {
    name = "root"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.bg.id
        timeout          = "5s"
      }
    }
  }
}

resource "yandex_alb_load_balancer" "alb" {
  name               = "hw4-alb"
  network_id         = yandex_vpc_network.net.id
  security_group_ids = [yandex_vpc_security_group.alb.id]

  allocation_policy {
    location {
      zone_id   = var.zone
      subnet_id = yandex_vpc_subnet.subnet.id
    }
  }

  listener {
    name = "http"
    endpoint {
      address {
        external_ipv4_address {}
      }
      ports = [80]
    }
    http {
      handler {
        http_router_id = yandex_alb_http_router.router.id
      }
    }
  }

  depends_on = [yandex_alb_virtual_host.vhost]
}
