# Changelog

Formato: [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/); versões em [SemVer](https://semver.org/lang/pt-BR/).

## [Não lançado]

### Adicionado

- Borda da VPS: Caddy único nas portas 80/443 (projeto Compose `borda`), HTTPS automático de `adm.idartinteriors.com` e `home.refixworks.com` e repasse para o Caddy de cada sistema pelas redes externas `borda-idart` e `borda-casa`; `scripts/preparar-borda.sh` (redes, `/srv/borda`, cópia dos certificados do idart, chave de deploy), `scripts/borda.sh` (validar, subir, atualizar, recarregar, estado, parar), `systemd/borda.service` e o runbook da troca (README §3).
