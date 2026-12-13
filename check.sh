#!/usr/bin/env bash
# Проводит все проверки на 6 и 8 баллов и пишет лог в evidence/checks.log
# Запуск из корня папки после terraform apply:  bash check.sh
set -u
cd "$(dirname "$0")"
mkdir -p evidence

KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519}"
tfo() { terraform -chdir=terraform output -raw "$1"; }

ALB=$(tfo alb_ip) && BASTION=$(tfo bastion_public_ip) && VM1=$(tfo vm1_ip) && VM2=$(tfo vm2_ip) \
  || { echo "Нет outputs: сначала выполните terraform apply"; exit 1; }

OPTS=(-i "$KEY" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=evidence/known_hosts -o ConnectTimeout=10)
on_bastion() { ssh "${OPTS[@]}" "ubuntu@$BASTION" "$@"; }
on_vm() {
  local ip=$1; shift
  ssh "${OPTS[@]}" -o ProxyCommand="ssh -i \"$KEY\" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=evidence/known_hosts -W %h:%p ubuntu@$BASTION" "ubuntu@$ip" "$@"
}
step() { echo; echo "===== [$(date '+%F %T %z')] $* ====="; }
requests() {
  for i in $(seq 1 "$1"); do
    echo "$(date '+%T')  $(curl -sS --max-time 5 -w '  HTTP %{http_code}' "http://$ALB/" 2>&1)"
  done
}

main() {
  step "Уровень 6: SSH на ВМ, hostname и ip -brief address"
  on_bastion 'echo "$ hostname"; hostname; echo "$ ip -brief address"; ip -brief address' \
    || { echo "ОШИБКА: нет SSH. Проверьте my_ip_cidr (VPN меняет IP) и ключ."; return 1; }

  step "Ждём, пока балансировщик увидит обе ВМ (до 10 минут)"
  local ok=0 seen
  for i in $(seq 1 60); do
    seen=$(for j in 1 2 3 4 5 6; do curl -s --max-time 5 "http://$ALB/"; echo; done)
    if grep -q 'from vm-1' <<<"$seen" && grep -q 'from vm-2' <<<"$seen"; then ok=1; break; fi
    sleep 10
  done
  [ "$ok" = 1 ] || { echo "ОШИБКА: за 10 минут обе ВМ не ответили"; return 1; }
  echo "Обе ВМ отвечают"

  step "Проверка 1: запросы на балансировщик $ALB"
  requests 10

  step "Проверка 3: прямой доступ закрыт (сервисы при этом работают)"
  for ip in "$VM1" "$VM2"; do
    echo "--- сервис на самой ВМ $ip"
    on_vm "$ip" 'hostname; systemctl is-active web; curl -sS --max-time 5 http://localhost:8080/health; echo'
    echo "--- из hw4-bastion на $ip:8080 (ожидается timeout)"
    on_bastion "curl -sS --max-time 5 http://$ip:8080/ ; echo \"curl exit code: \$?\""
  done

  step "Проверка 2: останавливаем сервис на vm-1"
  on_vm "$VM1" 'sudo systemctl stop web; echo "web on $(hostname): $(systemctl is-active web)"'
  echo "Ждём 30 секунд, чтобы сработали health checks"
  sleep 30
  step "Запросы после остановки vm-1 (все должны быть от vm-2)"
  requests 10

  step "Возвращаем сервис на vm-1"
  on_vm "$VM1" 'sudo systemctl start web; echo "web on $(hostname): $(systemctl is-active web)"'
  sleep 20
  requests 6
}

main 2>&1 | tee evidence/checks.log
