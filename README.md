# Deccorar · Ponto — descontinuado

Este sistema **não está mais em uso**. O controle de ponto da Deccorar deixou de ser
feito por aqui e ninguém acompanha os registros batidos nesta aplicação.

O repositório é mantido apenas como referência histórica. Ver
[`DESCOMISSIONAMENTO.md`](DESCOMISSIONAMENTO.md) para o roteiro de desligamento do
servidor — **incluindo a exportação obrigatória dos registros antes de desligar
qualquer coisa.**

## O que este repositório contém

Só o front-end: um único arquivo, `index.html`, com todo o HTML, CSS e JavaScript
da aplicação. Não há build, dependências ou pipeline — a página é servida estática.

**O back-end não está aqui.** A página consome uma API em `/api/*` servida por um
processo que vive fora deste repositório. No servidor de produção:

| | |
| --- | --- |
| Back-end | `/var/www/deccorar-ponto/server.js` (Node, pm2 `deccorar-ponto`) |
| Banco | `/var/www/deccorar-ponto/data/ponto.db` — SQLite via `better-sqlite3` |
| Sistema que o substituiu | `pontorh`, em `/opt/pontorh/backend` — base separada, não compartilha dados com este |

## Estado em produção

O serviço está **fora do ar desde 20/05/2026**, não por decisão, mas por defeito: o
binário nativo do `better-sqlite3` ficou incompatível com o Node do servidor depois
de uma atualização, e o processo passou a morrer na inicialização. Foram 6.662.534
reinícios em três meses, consumindo CPU continuamente, até o processo ser parado.

Na prática isso significa que **nenhum ponto foi registrado aqui desde 20/05/2026** e
o banco não recebeu escrita nesse período. Diagnóstico completo e roteiro de
desligamento em [`DESCOMISSIONAMENTO.md`](DESCOMISSIONAMENTO.md).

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
