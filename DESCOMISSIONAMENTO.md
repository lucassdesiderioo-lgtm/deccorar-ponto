# Roteiro de descomissionamento — deccorar-ponto

Comandos para rodar **no servidor**, por quem tem acesso a ele. Nada aqui foi
executado automaticamente.

A ordem importa: `pm2 stop` é reversível e resolve o consumo de CPU agora;
`pm2 delete` e a remoção de arquivos não são. Por isso a exportação dos dados fica
entre os dois.

---

## Passo 0 — Parar o crash loop (faça agora)

O processo está reiniciando em loop (665 restarts, uptime 0s, 100% de CPU). Ele já
não está servindo nada — um processo que morre antes de subir não responde a
requisição nenhuma. Parar não perde dado e devolve o processador na hora:

```bash
pm2 stop deccorar-ponto
pm2 status
```

Isso **não** apaga o processo da lista do pm2 nem toca no banco. Dá para reverter
com `pm2 start deccorar-ponto` a qualquer momento.

Antes de seguir, guarde o diagnóstico enquanto ele ainda existe — depois do
`pm2 delete` esse histórico some:

```bash
pm2 describe deccorar-ponto > ~/deccorar-ponto-describe.txt
pm2 logs deccorar-ponto --err --lines 200 --nostream > ~/deccorar-ponto-erros.txt
```

O `describe` mostra o campo `script path`, que é onde o back-end realmente mora — a
informação que falta neste repositório. Vale ler antes de continuar.

> Se o `script path` apontar para um `.html`, a causa do loop é essa: o Node tenta
> executar HTML como JavaScript e morre no primeiro caractere. Não muda o
> descomissionamento, mas explica o sintoma.

---

## Passo 1 — Exportar os registros (obrigatório, antes de apagar)

Registro de ponto tem retenção legal. Pela Portaria 671/2021 e pela CLT, os
registros precisam ser guardados por **5 anos**, e por mais tempo se houver
reclamatória trabalhista em curso. Desligar o serviço com os dados só no disco
daquele servidor é o jeito de perdê-los.

A exportação tem que sair **direto do banco**: a API não tem rota de dump — devolve
um dia por vez (`GET /api/registros?data=`) ou um colaborador por mês
(`GET /api/relatorio/:id/:mes`). E, com o processo parado, a API não responde de
qualquer forma.

Localize o banco a partir do `script path` do passo 0. Conforme o que encontrar:

**SQLite** (arquivo `.db`/`.sqlite` na pasta da aplicação):

```bash
cp caminho/do/banco.db ~/deccorar-ponto-backup-$(date +%F).db
sqlite3 caminho/do/banco.db .dump > ~/deccorar-ponto-dump-$(date +%F).sql

# CSVs legíveis por humanos, para quem for consultar depois sem ferramenta
sqlite3 -header -csv caminho/do/banco.db "SELECT * FROM registros;"      > ~/registros.csv
sqlite3 -header -csv caminho/do/banco.db "SELECT * FROM colaboradores;"  > ~/colaboradores.csv
sqlite3 -header -csv caminho/do/banco.db "SELECT * FROM atestados;"      > ~/atestados.csv
```

**MySQL / PostgreSQL:**

```bash
mysqldump -u USUARIO -p NOME_DO_BANCO > ~/deccorar-ponto-dump-$(date +%F).sql
# ou
pg_dump -U USUARIO NOME_DO_BANCO > ~/deccorar-ponto-dump-$(date +%F).sql
```

**Arquivos JSON soltos** (possível, dado o tamanho do sistema): copie a pasta de
dados inteira.

### Conferir antes de prosseguir

Backup que ninguém abriu não é backup. Verifique:

```bash
ls -lh ~/deccorar-ponto-*          # os arquivos existem e não estão com 0 byte
head -5 ~/registros.csv            # tem cabeçalho e linhas de verdade
wc -l ~/registros.csv              # a contagem faz sentido para o histórico da empresa
```

Confira também que o período coberto vai até o último dia em que o ponto foi usado
de fato, e **tire os arquivos do servidor** — copie para onde o RH/administrativo
consiga acessar depois que a máquina não existir mais. Um backup que só existe no
servidor que você vai desligar não serve para nada.

---

## Passo 2 — Remover o processo do pm2

Só depois de conferir o passo 1.

```bash
pm2 delete deccorar-ponto
pm2 save                  # sem isso, o processo volta no próximo reboot
pm2 status
```

O `pm2 save` é o que costuma ser esquecido: sem ele, a lista salva anteriormente é
restaurada no boot e o crash loop reaparece sozinho.

Se o pm2 não tiver mais nenhum processo e não for mais usado no servidor:

```bash
pm2 unstartup
```

---

## Passo 3 — Tirar a página do ar

Localize o `server_name` do site e remova a configuração do nginx (ajuste os
caminhos ao que estiver no servidor):

```bash
grep -rl "ponto" /etc/nginx/sites-enabled/
sudo rm /etc/nginx/sites-enabled/deccorar-ponto
sudo nginx -t && sudo systemctl reload nginx
```

`nginx -t` antes do reload evita derrubar os outros sites da máquina junto.

Se houver certificado dedicado, ele pode ser removido depois que o DNS sair:

```bash
sudo certbot delete --cert-name ponto.SEUDOMINIO.com.br
```

E, por fim, o registro de DNS que apontava para o serviço.

---

## Passo 4 — Encerramento

- [ ] Registros exportados, conferidos e **copiados para fora do servidor**
- [ ] Local do arquivo comunicado a quem responde por RH/pessoal
- [ ] Colaboradores avisados de que não devem mais bater ponto no endereço antigo
- [ ] Processo removido do pm2 e `pm2 save` executado
- [ ] Site removido do nginx e DNS ajustado
- [ ] Senha `deccorar2026` trocada onde quer que tenha sido reaproveitada
      (ver "Problemas conhecidos" no [README](README.md) — ela estava visível no
      código do front-end para qualquer pessoa que abrisse a página)

Só apague o diretório da aplicação e o banco do servidor depois que o item 1 estiver
confirmado por alguém além de quem executou o roteiro.
