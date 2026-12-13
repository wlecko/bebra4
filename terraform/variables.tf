variable "cloud_id" {
  type        = string
  description = "ID облака (yc config get cloud-id)"
}

variable "folder_id" {
  type        = string
  description = "ID каталога (yc config get folder-id)"
}

variable "zone" {
  type    = string
  default = "ru-central1-a"
}

variable "subnet_cidr" {
  type    = string
  default = "10.10.0.0/24"
}

variable "my_ip_cidr" {
  type        = string
  description = "Откуда разрешён SSH на тестовую ВМ: ваш IP/32 или 0.0.0.0/0 для Cloud Shell"
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}
