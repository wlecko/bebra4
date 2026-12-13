# ДЗ-4, уровни 6 и 8 (Terraform)
**Отчёт по ДЗ-4: [REPORT.md](REPORT.md)**
## Что создаётся

Сеть `hw4-net`, подсеть `10.10.0.0/24`, тестовая ВМ `hw4-bastion` (с публичным IP),
backend-ВМ `vm-1` и `vm-2` (без публичных IP), три группы безопасности и Application Load Balancer.

## Запуск из Yandex Cloud Shell (так разворачивалось)

```bash
bash go.sh            # terraform init + apply + проверки
bash go.sh destroy    # удаление
```

Папка должна лежать в `~/hw4`. Terraform запускается в `/tmp`, потому что домашняя папка Cloud Shell не даёт менять права файлов.

## Подготовка на своём компьютере (один раз)

1. Зарегистрироваться в [Yandex Cloud](https://yandex.cloud), привязать платёжный аккаунт, активировать стартовый грант.
   Настроить в биллинге бюджет с оповещением. **Сделать скриншот консоли после входа** (4 балла).
2. Установить [yc CLI](https://yandex.cloud/ru/docs/cli/quickstart) и выполнить `yc init`.
3. Установить [Terraform](https://yandex.cloud/ru/docs/tutorials/infrastructure-management/terraform-quickstart)
   и настроить зеркало провайдера по этой же инструкции (`~/.terraformrc`, в Windows `%APPDATA%\terraform.rc`):

   ```hcl
   provider_installation {
     network_mirror {
       url     = "https://terraform-mirror.yandexcloud.net/"
       include = ["registry.terraform.io/*/*"]
     }
     direct {
       exclude = ["registry.terraform.io/*/*"]
     }
   }
   ```
4. Если нет SSH-ключа без пароля или с паролем в ssh-agent: `ssh-keygen -t ed25519`.

Команды ниже для Linux, macOS, WSL или Git Bash.

## Запуск

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# cloud_id:   yc config get cloud-id
# folder_id:  yc config get folder-id
# my_ip_cidr: curl -4 ifconfig.me   (и дописать /32; VPN выключить)

export YC_TOKEN=$(yc iam create-token)
terraform init
terraform plan
terraform apply
cd ..
bash check.sh          # проверки, лог: evidence/checks.log
```

## Удаление (сразу после скриншотов: балансировщик и ВМ платные)

```bash
cd terraform
export YC_TOKEN=$(yc iam create-token)
terraform destroy
```

Затем убедиться в консоли, что не осталось ВМ, дисков, балансировщика и IP-адресов.
