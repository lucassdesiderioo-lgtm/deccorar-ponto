# Roteiro de descomissionamento — deccorar-ponto

Comandos para rodar **no servidor**, por quem tem acesso a ele. Nada aqui foi
executado automaticamente.

A ordem importa: `pm2 stop` é reversível e resolve o consumo de CPU agora;
`pm2 delete` e a remoção de arquivos não são. Por isso a exportação dos dados fica
entre os dois.

---

## Passo 0 — Parar o crash loop (faça agora)

O processo estava reiniciando em loop: **6.662.534 restarts**, uptime sempre 0s, CPU
no talo — cerca de 5 crashes por segundo, desde 17/08/2026. Ele não estava servindo
nada; um processo que morre antes de subir não responde a requisição nenhuma. Parar
não perde dado e devolve o processador na hora:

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

### Causa do loop (diagnosticada)

O back-end fica em `/var/www/deccorar-ponto/server.js` e usa `better-sqlite3`, um
módulo com binário nativo. O binário foi compilado contra `NODE_MODULE_VERSION 115`
(Node 20) e o servidor hoje roda **Node 22.23.2**, que exige a 127:

```
Error: The module '.../better-sqlite3/build/Release/better_sqlite3.node'
was compiled against a different Node.js version using NODE_MODULE_VERSION 115.
This version of Node.js requires NODE_MODULE_VERSION 127.
  code: 'ERR_DLOPEN_FAILED'
```

O `server.js:11` abre o banco na primeira linha de execução, então a falha acontece
antes de qualquer coisa subir. O `node_modules` é de 14/abr, compilado contra o Node
de então; a atualização automática do Node no servidor quebrou a compatibilidade e o
módulo nativo nunca foi recompilado.

**Quando o loop começou:** 17/08/2026. O campo `created at` do `pm2 describe` marca
2026-05-20, mas isso é a data em que o processo foi cadastrado no pm2, não o início
da falha — confundir os dois leva a subestimar a taxa de crash em seis vezes. As
duas evidências que fixam a data real: a última escrita no banco
(`ponto.db`, 17/08 09:24) e o último registro de ponto (17/08). Dividido por
15 dias, o contador dá ~5 crashes por segundo, coerente com o pm2 reiniciando um
processo que morre em milissegundos.

**Consequência que importa para o descomissionamento:** os dados vão até 17/08/2026 e
estão íntegros. O que falta é o período *depois* disso — ver a lacuna registrada no
[README](README.md#lacuna-no-registro-de-ponto).

Se em algum momento for preciso consultar os registros pela interface, o conserto é
`cd /var/www/deccorar-ponto && npm rebuild better-sqlite3`. Para exportar os dados
isso não é necessário: o SQLite é lido direto do arquivo, com o serviço parado.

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

O banco é **SQLite**, em `/var/www/deccorar-ponto/data/ponto.db` (216 KB). Com o
serviço parado o arquivo está em repouso, então copiar é seguro.

```bash
DB=/var/www/deccorar-ponto/data/ponto.db

# cópia fiel do arquivo + dump SQL
cp "$DB" ~/deccorar-ponto-backup-$(date +%F).db
sqlite3 "$DB" .dump > ~/deccorar-ponto-dump-$(date +%F).sql

# quais tabelas existem de fato, antes de exportar
sqlite3 "$DB" ".tables"

# CSVs legíveis por humanos, para quem for consultar depois sem ferramenta
sqlite3 -header -csv "$DB" "SELECT * FROM registros;"      > ~/registros.csv
sqlite3 -header -csv "$DB" "SELECT * FROM colaboradores;"  > ~/colaboradores.csv
sqlite3 -header -csv "$DB" "SELECT * FROM atestados;"      > ~/atestados.csv
```

Os nomes de tabela acima vêm das rotas da API e podem não bater com o schema real —
rode o `.tables` antes e ajuste. Se `sqlite3` não estiver instalado:
`apt install sqlite3`.

### Conferir antes de prosseguir

Backup que ninguém abriu não é backup. Verifique:

```bash
ls -lh ~/deccorar-ponto-*          # os arquivos existem e não estão com 0 byte
head -5 ~/registros.csv            # tem cabeçalho e linhas de verdade
wc -l ~/registros.csv              # a contagem faz sentido para o histórico da empresa

# a última batida registrada — deve bater com a data da queda (17/08/2026)
sqlite3 "$DB" "SELECT MAX(data) FROM registros;"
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

### Limpar o log de erro

Os 6,6 milhões de crashes escreveram um stack trace cada um:
`/root/.pm2/logs/deccorar-ponto-error.log` está com **6,7 GB**. Não é urgente (o
disco tem 80 GB livres), mas é gordura pura.

```bash
du -sh /root/.pm2/logs/deccorar-ponto-*.log
rm -f /root/.pm2/logs/deccorar-ponto-error.log /root/.pm2/logs/deccorar-ponto-out.log
```

Só depois de o passo 0 já ter guardado o trecho relevante em
`~/deccorar-ponto-erros.txt`. Vale conferir se os outros serviços do pm2 têm logs
crescendo sem rotação: `du -sh /root/.pm2/logs/`.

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
