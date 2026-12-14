# vps-borda

Borda da VPS da IDART (Scaleway AMS1, `51.15.44.60`): um Caddy que é o **único dono das portas 80/443**. Ele faz o HTTPS de cada domínio e repassa cada um para o Caddy do sistema dele:

| Domínio | Rede | Destino | Sistema |
|---|---|---|---|
| `adm.idartinteriors.com` | `borda-idart` (172.29.10.0/24) | `idart-web:80` | ERP IDART (`stephanzbti/idart-erp`, projeto Compose `idart`) |
| `home.refixworks.com` | `borda-casa` (172.29.20.0/24) | `casa-web:80` | Casa · Finanças (`stephanzbti/stephan-financas-backend`, projeto Compose `casa`) |

Por que existe: os dois sistemas dividem a VPS, mas não podem afetar um ao outro. Com a borda, cada sistema mantém o próprio Caddy (SPA, rotas, cabeçalhos de segurança), e o deploy de um nunca recarrega nem valida a configuração do outro. Os dois não compartilham nenhuma rede: só a borda está nas duas. O desenho completo está em `stephan-financas-backend/docs/contexto/CONTEXTO_HOSPEDAGEM.md` (H2, §2 e §4).

## Arquivos

| Caminho | O que é |
|---|---|
| `docker-compose.yml` | Projeto `borda`: só o `caddy` (Alpine, 128 MB), portas 80/443, redes externas `borda-idart` e `borda-casa` |
| `caddy/Caddyfile` | HTTPS automático obrigatório e um bloco por domínio, só com o repasse (`reverse_proxy`) |
| `.env.example` | Domínios, e-mail ACME, imagem fixa, `/srv/borda`. Sem segredos |
| `scripts/preparar-borda.sh` | Uma vez: redes, `/srv/borda`, cópia opcional dos certificados do idart, chave de deploy (`github-borda`) |
| `scripts/borda.sh` | `validar`, `subir`, `atualizar <tag>`, `recarregar`, `estado`, `parar` |
| `systemd/borda.service` | Sobe a borda no boot, independente do `idart.service` e do `casa.service` |

Estado no host: `/srv/borda/caddy/{data,config}` (conta ACME e certificados). Código em `/opt/borda`.

## Regras

- **Só domínio → sistema.** Rotas, cabeçalhos, limites de corpo e arquivos estáticos ficam no Caddy de cada sistema.
- **HTTPS automático obrigatório:** nada de `auto_https off` nem `disable_redirects`.
- **Mudança só por PR** e tag anotada `vX.Y.Z`; na VPS, `borda.sh atualizar <tag>` valida antes de aplicar.
- Os scripts daqui nunca mexem nos projetos `idart` e `casa`, nem em `/opt/idart`, `/srv/idart`, `/opt/casa` e `/srv/casa` (a única exceção é **ler** `/srv/idart/caddy/data` para copiar os certificados, uma vez).
- As redes `borda-*` são externas: um `docker compose down` de qualquer projeto não as apaga.

## 1. Preparar (uma vez)

Pela máquina local, com o acesso SSH do idart (`deploy-vps.ps1` de qualquer um dos dois repositórios):

```powershell
powershell -ExecutionPolicy Bypass -File deploy/scripts/deploy-vps.ps1 -Enviar <caminho>\vps-borda\scripts\preparar-borda.sh -Comando 'sudo bash ~/envio/preparar-borda.sh --copiar-certificados-idart && rm ~/envio/preparar-borda.sh'
```

Cadastre a chave pública mostrada no fim em **vps-borda › Settings › Deploy keys** (sem escrita). Depois, na VPS:

```bash
git clone git@github-borda:stephanzbti/vps-borda.git /opt/borda
cd /opt/borda && git checkout --detach v1.0.0
cp .env.example .env && nano .env      # ACME_EMAIL = o do /opt/idart/deploy/.env
sudo scripts/borda.sh validar
sudo install -m 644 systemd/borda.service /etc/systemd/system/ && sudo systemctl daemon-reload
```

**Não habilite o `borda.service` antes da troca.** Habilitado, num reinício da VPS a borda e o Caddy do idart disputariam as portas 80/443 no boot; se a borda ganhar, o idart fica fora do ar. Ele só é habilitado na seção 3, depois que o Caddy do idart deixou as portas.

## 2. Pré-requisitos da troca

- **Tag do idart** com o Caddy atrás da borda (PR "Caddy atrás da borda" no `idart-erp`): o `caddy` do idart deixa de publicar 80/443, entra na rede `borda-idart` com o alias `idart-web`, escuta HTTP e confia só na sub-rede da borda; o ERP confia no `X-Forwarded-For` da borda.
- A SPA dessa tag publicada (o `deploy-vps.ps1 -Tag` do idart já faz).
- Seção 1 feita e `borda.sh validar` OK.
- Horário combinado: o idart fica fora do ar por cerca de 1 minuto.

## 3. A troca (janela combinada)

```powershell
# 1. Deploy do idart com a tag nova. A partir do momento em que o deploy.sh recria o Caddy do idart sem as portas,
#    o idart fica inacessível de fora até o passo 2.
powershell -ExecutionPolicy Bypass -File deploy/scripts/deploy-vps.ps1 -Tag <tag-idart>      # no repositório idart-erp
```

```bash
# 2. Logo em seguida, na VPS:
cd /opt/borda && sudo scripts/borda.sh subir
sudo systemctl enable borda.service     # só agora: sobe a borda no boot
```

Conferir:

- `sudo scripts/borda.sh estado`: o `caddy` com `0.0.0.0:80->80` e `0.0.0.0:443->443`; `adm.idartinteriors.com` responde `200`.
- De fora: `curl -I https://adm.idartinteriors.com` → `200` com `strict-transport-security` (vindo do Caddy do idart); `curl -I http://adm.idartinteriors.com` → `308`; `/api/health` → `"status":"ok"`.
- `sudo docker ps --format '{{.Names}} {{.Ports}}'`: só a borda com portas publicadas.
- Login no ERP: o IP registrado nas sessões é o do navegador, não o da borda (`X-Forwarded-For`).
- `home.refixworks.com` responde `502` até o Casa · Finanças subir: esperado. A borda já emite o certificado dele.

### Voltar (se algo der errado)

```bash
cd /opt/borda && sudo scripts/borda.sh parar && sudo systemctl disable borda.service
cd /opt/idart && sudo deploy/scripts/rollback.sh
sudo docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d caddy   # recria o Caddy do idart COM as portas
```

O `rollback.sh` do idart não recria o Caddy; o `up -d caddy` com a tag anterior volta as portas 80/443 para ele. Os certificados originais do idart ficaram intactos em `/srv/idart/caddy/data`.

## 4. Operação

```bash
cd /opt/borda
sudo scripts/borda.sh estado
sudo scripts/borda.sh atualizar v1.1.0     # nova versão (ex.: domínio novo)
sudo docker compose --env-file .env logs -f --tail 100 caddy
```

**Atualizar a imagem do Caddy:** a mesma versão dos dois sistemas (`CADDY_IMAGEM`), por PR, nos três repositórios juntos.

## Fluxo de entrega

Nada direto no `main` (a partir do primeiro commit): branch `feature/<nome>` ou `fix/<nome>`, Pull Request em português, `CHANGELOG.md` em "Não lançado", tag anotada `vX.Y.Z` e `gh release create`.
