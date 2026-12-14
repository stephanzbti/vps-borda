#!/usr/bin/env bash
# Opera a borda. Rode como root, de /opt/borda:
#   sudo scripts/borda.sh validar               só valida o Caddyfile (não precisa da borda no ar nem das portas)
#   sudo scripts/borda.sh subir                 valida o Caddyfile e sobe (ou recria) a borda
#   sudo scripts/borda.sh atualizar <tag>       busca a tag, valida o Caddyfile dela e recarrega sem derrubar conexões
#   sudo scripts/borda.sh recarregar            recarrega o Caddyfile atual
#   sudo scripts/borda.sh estado                versão, contêiner e resposta de cada domínio
#   sudo scripts/borda.sh parar                 para a borda (os DOIS sistemas ficam inacessíveis de fora)
# Só o projeto Compose "borda": nada aqui mexe nos contêineres do idart nem da casa.

set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
ENV_ARQ="$RAIZ/.env"
COMPOSE=(docker compose -f "$RAIZ/docker-compose.yml" --env-file "$ENV_ARQ")
ACAO="${1:-}"

msg() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
erro() { printf '\033[1;31mErro: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || erro "rode como root (sudo)."
[ -f "$ENV_ARQ" ] || erro "$ENV_ARQ não existe: copie .env.example."
valor() { sed -n "s/^$1=//p" "$ENV_ARQ" | tail -n 1; }

validar() {
	"${COMPOSE[@]}" run --rm --no-deps -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null \
		|| erro "Caddyfile inválido; nada foi alterado."
}

recarregar() {
	"${COMPOSE[@]}" exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile \
		|| erro "o Caddy não recarregou e segue com a configuração anterior."
}

estado() {
	msg "Estado"
	echo "Versão: $(git -C "$RAIZ" describe --tags --always 2>/dev/null || echo '?')"
	"${COMPOSE[@]}" ps -a --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
	for d in "$(valor DOMINIO_IDART)" "$(valor DOMINIO_CASA)"; do
		[ -n "$d" ] || continue
		printf '  %-28s %s\n' "$d" "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$d:443:127.0.0.1" "https://$d/" || echo falhou)"
	done
}

case "$ACAO" in
	subir)
		msg "Validando o Caddyfile"; validar
		msg "Subindo a borda"; "${COMPOSE[@]}" up -d --wait --wait-timeout 60 caddy
		estado ;;
	atualizar)
		TAG="${2:-}"
		[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || erro "informe a tag (ex.: v1.0.0)."
		DONO=$(stat -c %U "$RAIZ")
		sudo -u "$DONO" git -C "$RAIZ" fetch --tags --quiet origin
		sudo -u "$DONO" git -C "$RAIZ" checkout --quiet --detach "refs/tags/$TAG"
		msg "Validando o Caddyfile de $TAG"; validar
		msg "Aplicando"
		# Mudança no compose (imagem, portas) recria o contêiner; só no Caddyfile, o reload basta.
		"${COMPOSE[@]}" up -d --wait --wait-timeout 60 caddy
		recarregar
		estado ;;
	validar) validar; echo "Caddyfile válido." ;;
	recarregar) validar; recarregar; estado ;;
	estado) estado ;;
	parar) "${COMPOSE[@]}" stop caddy; estado ;;
	*) erro "uso: borda.sh validar | subir | atualizar <tag> | recarregar | estado | parar" ;;
esac
