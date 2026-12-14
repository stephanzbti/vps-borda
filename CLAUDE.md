# vps-borda

Borda da VPS da IDART (`51.15.44.60`): Caddy único nas portas 80/443 que repassa `adm.idartinteriors.com` ao ERP IDART (`../ERP IDart`, rede `borda-idart`, `idart-web:80`) e `home.refixworks.com` ao Casa · Finanças (`../stephan/stephan-financas-backend`, rede `borda-casa`, `casa-web:80`). Runbook: [README.md](README.md). Desenho e porquê: `../stephan/stephan-financas-backend/docs/contexto/CONTEXTO_HOSPEDAGEM.md`.

- Só domínio → sistema; nada de rotas, cabeçalhos ou arquivos aqui. HTTPS automático obrigatório.
- Nunca mexer nos projetos Compose `idart` e `casa` nem nas pastas deles na VPS (só ler `/srv/idart/caddy/data`, uma vez, para copiar os certificados).
- Sub-redes fixas: `borda-idart` 172.29.10.0/24, `borda-casa` 172.29.20.0/24 (os sistemas confiam no `X-Forwarded-*` só delas).
- Imagem `caddy` com a mesma versão dos dois sistemas.
- Fluxo: branch + PR em português, CHANGELOG, tag anotada `vX.Y.Z`. Scripts `.sh` com LF.
