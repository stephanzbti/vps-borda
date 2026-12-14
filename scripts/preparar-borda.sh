#!/usr/bin/env bash
# Prepara a VPS para a borda (uma vez, idempotente). Rode como root:
#   sudo bash preparar-borda.sh [--usuario <admin>] [--copiar-certificados-idart]
#
# 1. Cria as redes externas borda-idart (172.29.10.0/24) e borda-casa (172.29.20.0/24), se não existirem.
# 2. Cria /srv/borda/caddy/{data,config}.
# 3. Com --copiar-certificados-idart: copia o estado do Caddy do idart (/srv/idart/caddy/data: conta ACME e o
#    certificado de adm.idartinteriors.com) para a borda, para que a troca não dependa de emitir certificado na hora.
#    Só copia (o original fica intacto, para o rollback) e só se /srv/borda/caddy/data estiver vazio.
# 4. Gera a chave SSH de deploy da borda (somente leitura no GitHub, só do vps-borda), o apelido github-borda no
#    ~/.ssh/config do administrador (sem tocar nas chaves do idart e da casa) e /opt/borda vazio para o clone.
# Não para, não recria e não altera nada do idart nem da casa.

set -euo pipefail

COPIAR=0
USUARIO="${SUDO_USER:-}"
while [ $# -gt 0 ]; do
	case "$1" in
		--usuario) USUARIO="$2"; shift 2 ;;
		--copiar-certificados-idart) COPIAR=1; shift ;;
		*) echo "Opção desconhecida: $1" >&2; exit 2 ;;
	esac
done

msg() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
erro() { printf '\033[1;31mErro: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || erro "rode como root (sudo)."
command -v docker >/dev/null || erro "o Docker não está instalado."
[[ "$USUARIO" =~ ^[a-z][a-z0-9_-]{2,31}$ ]] && id "$USUARIO" >/dev/null 2>&1 \
	|| erro "informe --usuario com o administrador da VPS (o mesmo do idart)."

rede() {
	local nome="$1" sub="$2" atual
	if docker network inspect "$nome" >/dev/null 2>&1; then
		atual=$(docker network inspect -f '{{range .IPAM.Config}}{{.Subnet}}{{end}}' "$nome")
		[ "$atual" = "$sub" ] || erro "a rede $nome já existe com outra sub-rede ($atual)."
		echo "$nome: já existe ($sub)."
	else
		docker network create --driver bridge --subnet "$sub" --label "vps.borda=${nome#borda-}" "$nome" >/dev/null
		echo "$nome: criada ($sub)."
	fi
}

msg "Redes da borda"
rede borda-idart 172.29.10.0/24
rede borda-casa 172.29.20.0/24

msg "Estrutura de /srv/borda"
install -d -m 755 /srv/borda
install -d -m 700 /srv/borda/caddy /srv/borda/caddy/data /srv/borda/caddy/config

if [ "$COPIAR" -eq 1 ]; then
	msg "Copiando o estado do Caddy do idart (conta ACME e certificados)"
	[ -d /srv/idart/caddy/data/caddy ] || erro "/srv/idart/caddy/data/caddy não existe."
	[ -z "$(ls -A /srv/borda/caddy/data)" ] || erro "/srv/borda/caddy/data não está vazio; nada copiado."
	cp -a /srv/idart/caddy/data/. /srv/borda/caddy/data/
	find /srv/borda/caddy/data -name '*.crt' -path '*certificates*' -printf '  %P\n'
fi

msg "Chave de deploy da borda (somente leitura no GitHub)"
DIR_SSH="/home/$USUARIO/.ssh"
CHAVE="$DIR_SSH/borda_deploy"
install -d -m 700 -o "$USUARIO" -g "$USUARIO" "$DIR_SSH"
[ -f "$CHAVE" ] || sudo -u "$USUARIO" ssh-keygen -t ed25519 -N "" -C "deploy vps-borda $(hostname)" -f "$CHAVE" >/dev/null
if ! grep -q '^Host github-borda$' "$DIR_SSH/config" 2>/dev/null; then
	sudo -u "$USUARIO" tee -a "$DIR_SSH/config" >/dev/null <<EOC

Host github-borda
  HostName github.com
  User git
  IdentityFile $CHAVE
  IdentitiesOnly yes
EOC
	chmod 600 "$DIR_SSH/config"
fi
install -d -m 755 -o "$USUARIO" -g "$USUARIO" /opt/borda

cat <<EOM

────────────────────────────────────────────────────────────────────
Borda preparada. Próximos passos (README.md, seções 2 e 3):

1. GitHub, repositório vps-borda › Settings › Deploy keys › Add deploy key (SEM escrita):

$(cat "$CHAVE.pub")

2. Como $USUARIO:
     git clone git@github-borda:stephanzbti/vps-borda.git /opt/borda
     cd /opt/borda && cp .env.example .env   # ACME_EMAIL igual ao do /opt/idart/deploy/.env
     sudo scripts/borda.sh validar
────────────────────────────────────────────────────────────────────
EOM
