#!/usr/bin/env bash
#
# Exporta os dados do deccorar-ponto antes do descomissionamento.
#
# Somente leitura: abre o banco com -readonly e nunca escreve, move ou apaga
# nada na origem. Pode rodar quantas vezes quiser.
#
#   ./exportar-dados.sh [caminho/do/banco.db] [pasta/de/destino]
#
# Padrões: /var/www/deccorar-ponto/data/ponto.db  ->  ~/deccorar-ponto-export-AAAA-MM-DD

set -euo pipefail

DB="${1:-/var/www/deccorar-ponto/data/ponto.db}"
DEST="${2:-$HOME/deccorar-ponto-export-$(date +%F)}"

erro() { echo "ERRO: $*" >&2; exit 1; }

command -v sqlite3 >/dev/null || erro "sqlite3 não instalado. Rode: apt install sqlite3"
[ -f "$DB" ] || erro "banco não encontrado em $DB"

# O serviço precisa estar parado: exportar com a aplicação escrevendo pode
# capturar um estado inconsistente.
if command -v pm2 >/dev/null; then
  PID=$(pm2 pid deccorar-ponto 2>/dev/null | tr -dc '0-9' || true)
  if [ -n "$PID" ] && [ "$PID" != "0" ]; then
    erro "o processo deccorar-ponto está rodando (pid $PID). Rode 'pm2 stop deccorar-ponto' antes."
  fi
fi

mkdir -p "$DEST"
echo "Origem : $DB"
echo "Destino: $DEST"
echo

# --- integridade -------------------------------------------------------------
# Um banco corrompido exporta sem reclamar e o problema só aparece meses depois.
echo "== Integridade =="
if ! INTEG=$(sqlite3 -readonly "$DB" "PRAGMA integrity_check;" 2>&1); then
  echo "$INTEG" >&2
  erro "não foi possível ler '$DB' como banco SQLite. Confirme o caminho antes de apagar qualquer coisa."
fi
echo "$INTEG"
[ "$INTEG" = "ok" ] || erro "integridade comprometida — pare e investigue antes de apagar qualquer coisa"
echo

# --- cópia consistente -------------------------------------------------------
# .backup (API de backup online do SQLite) em vez de cp: se houver -wal com
# transações ainda não integradas, o cp levaria um banco pela metade.
echo "== Cópia do banco =="
sqlite3 -readonly "$DB" ".backup '$DEST/ponto.db'"
echo "ponto.db"

for sidecar in "$DB-wal" "$DB-shm"; do
  [ -f "$sidecar" ] && cp "$sidecar" "$DEST/" && echo "$(basename "$sidecar") (sidecar preservado)"
done

# Anexos: a tabela de atestados guarda metadados, mas os arquivos em si ficam
# no disco. Exportar um sem o outro deixa a prova pela metade.
UPLOADS="$(dirname "$DB")/uploads"
if [ -d "$UPLOADS" ]; then
  cp -r "$UPLOADS" "$DEST/uploads"
  N_UP=$(find "$UPLOADS" -type f | wc -l)
  echo "uploads/ ($N_UP arquivo(s), $(du -sh "$UPLOADS" | cut -f1))"
else
  echo "uploads/ não encontrado em $(dirname "$DB") — confira se há anexos em outro lugar"
fi

# Dump SQL: legível, versionável e restaurável em qualquer SQLite futuro,
# mesmo que o formato binário mude.
sqlite3 -readonly "$DB" .dump > "$DEST/ponto.sql"
echo "ponto.sql"
echo

# --- CSV por tabela ----------------------------------------------------------
echo "== Tabelas =="
MANIFESTO="$DEST/MANIFESTO.txt"
{
  echo "Exportação deccorar-ponto"
  echo "Data da exportação: $(date '+%F %T %Z')"
  echo "Origem: $DB"
  echo "Integridade: $INTEG"
  echo "Anexos (uploads/): ${N_UP:-0} arquivo(s)"
  echo
  printf '%-24s %10s\n' "TABELA" "LINHAS"
} > "$MANIFESTO"

TABELAS=$(sqlite3 -readonly "$DB" "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name;")
[ -n "$TABELAS" ] || erro "nenhuma tabela encontrada — o arquivo é mesmo o banco do ponto?"

while IFS= read -r t; do
  [ -z "$t" ] && continue
  sqlite3 -readonly -header -csv "$DB" "SELECT * FROM \"$t\";" > "$DEST/$t.csv"
  n=$(sqlite3 -readonly "$DB" "SELECT COUNT(*) FROM \"$t\";")
  printf '%-24s %10s\n' "$t" "$n"
  printf '%-24s %10s\n' "$t" "$n" >> "$MANIFESTO"

  # Se a tabela tiver coluna de data, registra o período coberto — é o que diz
  # se o histórico está inteiro ou se falta pedaço.
  if sqlite3 -readonly "$DB" "PRAGMA table_info(\"$t\");" | cut -d'|' -f2 | grep -qx "data"; then
    periodo=$(sqlite3 -readonly "$DB" "SELECT MIN(data) || ' até ' || MAX(data) FROM \"$t\" WHERE data IS NOT NULL;")
    echo "    período: $periodo"
    echo "    período: $periodo" >> "$MANIFESTO"
  fi
done <<< "$TABELAS"
echo

# --- verificação -------------------------------------------------------------
# Backup que ninguém conferiu não é backup.
echo "== Verificação =="
vazios=$(find "$DEST" -type f -empty -print)
if [ -n "$vazios" ]; then
  echo "AVISO: arquivos vazios gerados (tabela sem linhas, ou falha):"
  echo "$vazios" | sed 's/^/  /'
fi

( cd "$DEST" && find . -type f ! -name SHA256SUMS -exec sha256sum {} + > SHA256SUMS 2>/dev/null || true )
echo "SHA256SUMS gerado"

PACOTE="$DEST.tar.gz"
tar -czf "$PACOTE" -C "$(dirname "$DEST")" "$(basename "$DEST")"
echo "Pacote: $PACOTE ($(du -h "$PACOTE" | cut -f1))"
echo

echo "== Resumo =="
cat "$MANIFESTO"
echo
echo "Confira o período coberto acima: a última batida deve bater com a data em"
echo "que o serviço parou de subir (17/08/2026 na queda diagnosticada). Se for"
echo "muito anterior, ou se as contagens não fizerem sentido para o tamanho da"
echo "empresa, PARE — o arquivo no disco pode não ser o banco completo."
echo
echo "PRÓXIMO PASSO, o que dá sentido a tudo isto — tirar o pacote do servidor."
echo "Da sua máquina:"
echo
echo "    scp root@<servidor>:$PACOTE ."
echo
echo "Só remova qualquer coisa do servidor depois que o pacote estiver guardado"
echo "em outro lugar e alguém do RH/administrativo souber onde ele está."
