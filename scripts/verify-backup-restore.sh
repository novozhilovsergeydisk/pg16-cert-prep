#!/usr/bin/env bash
set -euo pipefail

BACKUP_FILE="${1:-}"

if [[ -z "$BACKUP_FILE" ]]; then
  if [[ "$(uname -s)" == "Darwin" ]]; then
    SEARCH_DIR="$HOME/Backups/pg16-server"
  else
    SEARCH_DIR="/root/backups/pg16_cert"
  fi
  BACKUP_FILE="$(ls -1t "$SEARCH_DIR"/pg16_cert-*.sql.gz "$SEARCH_DIR"/pg16_cert-*.dump 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "$BACKUP_FILE" || ! -f "$BACKUP_FILE" ]]; then
  echo "ERROR: Файл резервной копии не найден: ${BACKUP_FILE:-<не указан>}" >&2
  exit 1
fi

echo "==> Проверка резервной копии: $BACKUP_FILE"

CANDIDATE_DIRS=(
  "/usr/local/opt/postgresql@17/bin"
  "/usr/local/opt/postgresql@16/bin"
  "/opt/homebrew/opt/postgresql@17/bin"
  "/opt/homebrew/opt/postgresql@16/bin"
  "/Applications/Postgres.app/Contents/Versions/latest/bin"
  "/usr/lib/postgresql/17/bin"
  "/usr/lib/postgresql/16/bin"
)

PG_BIN_DIR=""
for dir in "${CANDIDATE_DIRS[@]}"; do
  if [[ -x "$dir/initdb" && -x "$dir/pg_ctl" && -x "$dir/psql" && -x "$dir/pg_restore" ]]; then
    PG_BIN_DIR="$dir"
    break
  fi
done

if [[ -n "$PG_BIN_DIR" ]]; then
  export PATH="$PG_BIN_DIR:$PATH"
fi

for bin in initdb pg_ctl psql pg_restore; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "ERROR: Не найден обязательный бинарник: $bin" >&2
    exit 1
  fi
done

PSQL_VER="$(psql -V | awk '{print $3}' | sed -E 's/[^0-9.].*$//')"
MAJOR="${PSQL_VER%%.*}"
MINOR="${PSQL_VER#*.}"
MINOR="${MINOR%%.*}"

if [[ "$MAJOR" -lt 16 ]] || \
   [[ "$MAJOR" -eq 16 && "$MINOR" -lt 14 ]] || \
   [[ "$MAJOR" -eq 17 && "$MINOR" -lt 6 ]]; then
  echo "ERROR: Версия psql $PSQL_VER не поддерживается (требуется >= 16.14 или >= 17.6)" >&2
  exit 1
fi

echo "==> Используется PostgreSQL $PSQL_VER ($(command -v psql))"

TMPDIR="$(mktemp -d /tmp/pg16-restore-verify.XXXXXXXX)"
PGDATA="$TMPDIR/data"
PORT=5479

cleanup() {
  if [[ -d "$PGDATA" ]]; then
    pg_ctl -D "$PGDATA" -m immediate stop >/dev/null 2>&1 || true
  fi
  rm -rf "$TMPDIR"
}
trap cleanup EXIT

initdb -D "$PGDATA" -U postgres --auth=trust --no-locale --encoding=UTF8 >/dev/null
pg_ctl -D "$PGDATA" -l "$TMPDIR/pg.log" -o "-p $PORT -k $TMPDIR -c listen_addresses=''" start >/dev/null

psql_v() {
  psql -h "$TMPDIR" -p "$PORT" -U postgres "$@"
}

for role in pg16_owner pg16_cert; do
  psql_v -d postgres -v ON_ERROR_STOP=1 -c "DO \$\$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$role') THEN CREATE ROLE \"$role\" NOLOGIN; END IF; END \$\$;" >/dev/null
done
psql_v -d postgres -v ON_ERROR_STOP=1 -c "CREATE DATABASE pg16_cert_verify OWNER pg16_owner;" >/dev/null

case "$BACKUP_FILE" in
  *.sql.gz)
    gunzip -c "$BACKUP_FILE" | psql_v -d pg16_cert_verify -v ON_ERROR_STOP=1 --single-transaction >/dev/null
    ;;
  *.dump)
    pg_restore -h "$TMPDIR" -p "$PORT" -U postgres -d pg16_cert_verify --exit-on-error --single-transaction "$BACKUP_FILE" >/dev/null
    ;;
  *)
    echo "ERROR: Неподдерживаемый формат файла (ожидается .sql.gz или .dump)" >&2
    exit 1
    ;;
esac

echo "==> Дамп успешно восстановлен в изолированную БД pg16_cert_verify"
echo "==> Количество строк в таблицах схемы public:"
TABLES="$(psql_v -d pg16_cert_verify -t -A -c "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename;")"

for t in $TABLES; do
  cnt="$(psql_v -d pg16_cert_verify -t -A -c "SELECT count(*) FROM public.\"$t\";")"
  printf "  %-28s %s\n" "$t" "$cnt"
done

for req_nonempty in users categories questions; do
  cnt="$(psql_v -d pg16_cert_verify -t -A -c "SELECT count(*) FROM public.\"$req_nonempty\";")"
  if [[ "$cnt" -eq 0 ]]; then
    echo "ERROR: Обязательная таблица $req_nonempty пуста!" >&2
    exit 1
  fi
done

for req_table in snapshot_storage_usage sync_changes sync_heads; do
  exists="$(psql_v -d pg16_cert_verify -t -A -c "SELECT to_regclass('public.$req_table') IS NOT NULL;")"
  if [[ "$exists" != "t" ]]; then
    echo "ERROR: Отсутствует обязательная таблица $req_table!" >&2
    exit 1
  fi
done

echo "==> Проверка последовательностей (sequences):"
psql_v -d pg16_cert_verify -t -A -c "
DO \$\$
DECLARE
  r RECORD;
  seq_val bigint;
  is_called boolean;
  max_id bigint;
BEGIN
  FOR r IN
    SELECT
      n.nspname AS schema_name,
      c.relname AS table_name,
      a.attname AS column_name,
      pg_get_serial_sequence(format('%I.%I', n.nspname, c.relname), a.attname) AS seq_name
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_attribute a ON a.attrelid = c.oid
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND a.attnum > 0
      AND NOT a.attisdropped
      AND pg_get_serial_sequence(format('%I.%I', n.nspname, c.relname), a.attname) IS NOT NULL
  LOOP
    EXECUTE format('SELECT last_value, is_called FROM %s', r.seq_name) INTO seq_val, is_called;
    EXECUTE format('SELECT coalesce(max(%I), 0) FROM %I.%I', r.column_name, r.schema_name, r.table_name) INTO max_id;
    IF max_id > 0 AND (NOT is_called OR seq_val < max_id) THEN
      RAISE EXCEPTION 'Sequence % out of sync: last_value=%, is_called=%, max(%)=%', r.seq_name, seq_val, is_called, r.column_name, max_id;
    END IF;
  END LOOP;
END \$\$;
" >/dev/null

echo "==> OK: Все проверки целостности данных и последовательностей пройдены."
