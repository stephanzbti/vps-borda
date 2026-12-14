# Changelog

Formato: [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/); versões em [SemVer](https://semver.org/lang/pt-BR/).

## [Não lançado]

## [1.0.0] - 2026-12-14

### Corrigido

- Runbook: o `borda.service` só é habilitado na troca (§3), nunca na preparação (§1). Habilitado antes, um reinício da VPS punha a borda e o Caddy do idart disputando as portas 80/443 no boot. A volta (§3) também o desabilita.

### Adicionado

- Borda da VPS: Caddy único nas portas 80/443 (projeto Compose `borda`), HTTPS automático de `adm.idartinteriors.com` e `home.refixworks.com` e repasse para o Caddy de cada sistema pelas redes externas `borda-idart` e `borda-casa`; `scripts/preparar-borda.sh` (redes, `/srv/borda`, cópia dos certificados do idart, chave de deploy), `scripts/borda.sh` (validar, subir, atualizar, recarregar, estado, parar), `systemd/borda.service` e o runbook da troca (README §3).
