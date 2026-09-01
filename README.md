# Deccorar · Ponto — descontinuado

Este sistema **não está mais em uso**. O controle de ponto da Deccorar deixou de ser
feito por aqui e ninguém acompanha os registros batidos nesta aplicação.

O repositório é mantido apenas como referência histórica. Ver
[`DESCOMISSIONAMENTO.md`](DESCOMISSIONAMENTO.md) para o roteiro de desligamento do
servidor — **incluindo a exportação obrigatória dos registros antes de desligar
qualquer coisa.**

## O que este repositório contém

Só o front-end: `index.html`, com todo o HTML, CSS e JavaScript da aplicação. Não há
build, dependências ou pipeline.

| Arquivo | Para que serve |
| --- | --- |
| `index.html` | a aplicação como era, preservada para referência. **Não é mais servida** — o processo que a entregava foi removido |
| `descontinuado.html` | o aviso que está no ar hoje em `ponto.deccorar.store:8080` |
| `nginx-descontinuado.conf` | o bloco de servidor que serve esse aviso |
| `exportar-dados.sh` | exportação dos dados do banco, somente leitura |

**O back-end não está aqui.** A página consome uma API em `/api/*` servida por um
processo que vive fora deste repositório. No servidor de produção:

| | |
| --- | --- |
| Back-end | `/var/www/deccorar-ponto/server.js` (Node, pm2 `deccorar-ponto`) |
| Banco | `/var/www/deccorar-ponto/data/ponto.db` — SQLite via `better-sqlite3` |
| Sistema que o substituiu | `pontorh`, em `/opt/pontorh/backend` — base separada, não compartilha dados com este |

## Estado em produção

O serviço saiu do ar em **17/08/2026**, não por decisão, mas por defeito: o binário
nativo do `better-sqlite3` ficou incompatível com o Node do servidor depois de uma
atualização automática, e o processo passou a morrer na inicialização. Foram
6.662.534 reinícios — cerca de 5 por segundo, por quinze dias — consumindo CPU
continuamente, até o processo ser parado em 01/09/2026.

A aplicação funcionou normalmente até ali: o banco exportado tem 2.108 registros de
ponto, de 14/04/2026 a 17/08/2026, e 22 colaboradores cadastrados.

### Lacuna no registro de ponto

Entre a queda (17/08) e a entrada do `pontorh` em produção (~28/08) houve
**aproximadamente 11 dias sem nenhum sistema de ponto no ar**. Esse período não foi
registrado em lugar nenhum e precisa ser reconstruído pelo RH por outros meios, com
o motivo documentado — é uma lacuna que aparece em fiscalização.

Diagnóstico completo e roteiro de desligamento em
[`DESCOMISSIONAMENTO.md`](DESCOMISSIONAMENTO.md).

## O que o sistema fazia

Registro de ponto por PIN, em cinco telas:

| Tela | Função |
| --- | --- |
| Registrar ponto | Colaborador digita o PIN e bate entrada, pausa, retorno ou saída |
| Dashboard | Visão do dia por colaborador, com saldo de horas |
| Comportamento | Consolidado mensal de atrasos, faltas e horas extras |
| Colaboradores | Cadastro, PIN e exclusão de colaboradores |
| Jornada | Configuração de entrada, saída, carga diária, pausa e tolerância |

Jornada padrão embutida no código: entrada 07:00, saída 17:00, carga 528 min,
pausa 72 min, tolerância 5 min.

## API consumida pelo front-end

Útil para quem for procurar o back-end ou entender o formato dos dados.

```
GET    /api/colaboradores
POST   /api/colaboradores
PUT    /api/colaboradores/:id/pin
DELETE /api/colaboradores/:id

GET    /api/registros?data=YYYY-MM-DD[&colab_id=]
POST   /api/registros
DELETE /api/registros/:id

GET    /api/relatorio/:colab_id/:mes
GET    /api/atestados?mes=YYYY-MM
POST   /api/atestados
DELETE /api/atestados/:id

GET    /api/config/jornada        POST /api/config/jornada
GET    /api/config/admin          POST /api/config/admin
POST   /api/auth/pin              POST /api/auth/admin
```

Repare que **não existe rota de exportação em massa**: `GET /api/registros` devolve
um único dia por vez e `/api/relatorio` um colaborador por mês. A exportação dos
dados históricos precisa sair direto do banco, não da API.

## Problemas conhecidos (não corrigidos)

Ficam registrados porque o código continua público neste repositório, não porque
haja intenção de corrigi-los.

- **Credenciais de gestor expostas no cliente.** O `index.html` traz
  `adminPass='deccorar2026'` fixo no código, e o front busca usuário e senha reais
  via `GET /api/config/admin` para comparar no navegador. Qualquer pessoa que abrisse
  a página conseguia ler a senha do gestor. Se essa senha foi reaproveitada em outro
  sistema, troque lá.
- **Autenticação sem sessão.** O acesso de gestor era uma flag em memória no
  JavaScript; as rotas da API não eram protegidas pelo que se vê no front-end.
- **PINs de colaborador trafegam em texto puro** para `POST /api/auth/pin`.
