# bash ~/hw4/go.sh          - развернуть и проверить
# bash ~/hw4/go.sh destroy  - удалить
set -eu
SRC=$HOME/hw4
W=/tmp/hw4
mkdir -p $W/terraform $W/evidence
cp $SRC/check.sh $W/
cp $SRC/terraform/*.tf $SRC/terraform/*.tftpl $SRC/terraform/server.py $W/terraform/
if [ -f $SRC/terraform.tfstate ]; then cat $SRC/terraform.tfstate > $W/terraform/terraform.tfstate; fi
save() {
  if [ -f $W/terraform/terraform.tfstate ]; then cat $W/terraform/terraform.tfstate > $SRC/terraform.tfstate; fi
  if [ -f $W/evidence/checks.log ]; then cat $W/evidence/checks.log > $SRC/evidence/checks.log; fi
}
trap save EXIT
[ -f $HOME/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N "" -f $HOME/.ssh/id_ed25519
cat $HOME/.ssh/id_ed25519 > $W/key
cat $HOME/.ssh/id_ed25519.pub > $W/key.pub
chmod 600 $W/key
export SSH_KEY=$W/key
export TF_VAR_ssh_public_key_path=$W/key.pub
cat > $W/terraform/terraform.tfvars <<VARS
cloud_id   = "$(yc config get cloud-id)"
folder_id  = "$(yc config get folder-id)"
my_ip_cidr = "0.0.0.0/0"
VARS
export YC_TOKEN=$(yc iam create-token)
terraform -chdir=$W/terraform init
terraform -chdir=$W/terraform ${1:-apply}
if [ "${1:-apply}" = apply ]; then bash $W/check.sh; fi
