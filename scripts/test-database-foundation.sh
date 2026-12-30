#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PG_BIN="${PG_BIN:-/opt/homebrew/opt/postgresql@17/bin}"
MIGRATION="$ROOT_DIR/supabase/migrations/20261230042617_melody_database_foundation.sql"
TEST_SQL="$ROOT_DIR/supabase/tests/database_foundation.sql"

for tool in initdb pg_ctl psql createdb pg_isready; do
  if [[ ! -x "$PG_BIN/$tool" ]]; then
    echo "BLOCKED: missing executable $PG_BIN/$tool" >&2
    exit 2
  fi
done
[[ -r "$MIGRATION" ]] || { echo "BLOCKED: migration file unavailable" >&2; exit 2; }
[[ -r "$TEST_SQL" ]] || { echo "BLOCKED: foundation test file unavailable" >&2; exit 2; }

SERVER_VERSION="$("$PG_BIN/postgres" --version)"
EXPECTED_PG_MAJOR="${EXPECTED_PG_MAJOR:-17}"
[[ "$SERVER_VERSION" == *"$EXPECTED_PG_MAJOR."* ]] || {
  echo "BLOCKED: this test runner requires PostgreSQL server major $EXPECTED_PG_MAJOR; found $SERVER_VERSION" >&2
  exit 2
}

TMP_BASE="${TMPDIR:-/private/tmp}"
TMP_BASE="${TMP_BASE%/}"
TMP_ROOT="$(mktemp -d "$TMP_BASE/melody-t15-foundation.XXXXXX")"
case "$TMP_ROOT" in
  /private/tmp/melody-t15-foundation.*|/var/folders/*/T/melody-t15-foundation.*) ;;
  *) echo "BLOCKED: unexpected temporary path: $TMP_ROOT" >&2; exit 2 ;;
esac
PGDATA="$TMP_ROOT/data"
SOCKET_DIR="$TMP_ROOT/socket"
LOG_FILE="$TMP_ROOT/postgres.log"
PORT=55439
mkdir -m 700 "$SOCKET_DIR"

cleanup() {
  if [[ -f "$PGDATA/postmaster.pid" ]]; then
    "$PG_BIN/pg_ctl" -D "$PGDATA" -m fast -w stop >/dev/null 2>&1 || true
  fi
  case "$TMP_ROOT" in
    /private/tmp/melody-t15-foundation.*|/var/folders/*/T/melody-t15-foundation.*)
      rm -rf "$TMP_ROOT"
      ;;
    *) echo "WARNING: left unexpected temporary directory in place: $TMP_ROOT" >&2 ;;
  esac
}
trap cleanup EXIT INT TERM

echo "PostgreSQL server: $SERVER_VERSION"
echo "Disposable cluster directory: $TMP_ROOT"
"$PG_BIN/initdb" -D "$PGDATA" --username="$(id -un)" --auth-local=trust --auth-host=scram-sha-256
"$PG_BIN/pg_ctl" -D "$PGDATA" -l "$LOG_FILE" \
  -o "-c listen_addresses='' -c unix_socket_directories='$SOCKET_DIR' -c port=$PORT" \
  -w start

PSQL=("$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -h "$SOCKET_DIR" -p "$PORT" -U "$(id -un)")
CREATEDB=("$PG_BIN/createdb" -h "$SOCKET_DIR" -p "$PORT" -U "$(id -un)")

"${CREATEDB[@]}" melody_fresh
"${PSQL[@]}" -d melody_fresh -q -c \
  'CREATE SCHEMA auth; CREATE TABLE auth.users (id uuid PRIMARY KEY);'

echo "Applying foundation migration to fresh disposable database (pass 1)..."
"${PSQL[@]}" -d melody_fresh -q -f "$MIGRATION"
fresh_fingerprint() {
  "${PSQL[@]}" -d melody_fresh -Atq -c \
    "SELECT (SELECT count(*) FROM pg_constraint WHERE connamespace='public'::regnamespace)::text || ':' || (SELECT count(*) FROM pg_indexes WHERE schemaname='public')::text || ':' || (SELECT count(*) FROM information_schema.columns WHERE table_schema='public')::text"
}
FINGERPRINT_BEFORE="$(fresh_fingerprint)"
echo "Applying foundation migration to same database (idempotency pass)..."
"${PSQL[@]}" -d melody_fresh -q -f "$MIGRATION"
FINGERPRINT_AFTER="$(fresh_fingerprint)"
[[ "$FINGERPRINT_BEFORE" == "$FINGERPRINT_AFTER" ]] || {
  echo "FAIL: idempotency changed public catalog counts ($FINGERPRINT_BEFORE -> $FINGERPRINT_AFTER)" >&2
  exit 1
}
echo "PASS: migration rerun leaves public constraint/index/column counts unchanged ($FINGERPRINT_AFTER)"
echo "Running constraint and referential-action suite..."
"${PSQL[@]}" -d melody_fresh -q -f "$TEST_SQL"

"${CREATEDB[@]}" melody_legacy
"${PSQL[@]}" -d melody_legacy -q <<'SQL'
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
-- Shape recovered by T-12C-R16: empty albums/songs with their original IDs,
-- artist links, composite album target key, and composite Song FK.
CREATE TABLE public.albums (id uuid PRIMARY KEY, artist_id uuid NOT NULL);
CREATE TABLE public.songs (id uuid PRIMARY KEY, album_id uuid, artist_id uuid NOT NULL);
ALTER TABLE public.albums ADD CONSTRAINT albums_id_artist_id_key UNIQUE (id, artist_id);
ALTER TABLE public.songs ADD CONSTRAINT fk_songs_albums_artist
  FOREIGN KEY (album_id, artist_id)
  REFERENCES public.albums(id, artist_id)
  ON DELETE SET NULL (album_id);
SQL

echo "Applying foundation migration to disposable legacy-shape database..."
"${PSQL[@]}" -d melody_legacy -q -f "$MIGRATION"
"${PSQL[@]}" -d melody_legacy -q <<'SQL'
DO $$
DECLARE
  table_count integer;
  column_count integer;
  fk_definition text;
BEGIN
  SELECT count(*) INTO table_count
    FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public' AND c.relkind='r'
     AND c.relname = ANY (ARRAY['users','songs','artists','albums','genres','playlists','playlist_songs','favorites','play_history']);
  IF table_count <> 9 THEN RAISE EXCEPTION 'FAIL: legacy reconcile table count %, expected 9', table_count; END IF;
  SELECT count(*) INTO column_count FROM information_schema.columns WHERE table_schema='public';
  IF column_count <> 41 THEN RAISE EXCEPTION 'FAIL: legacy reconcile column count %, expected 41', column_count; END IF;
  SELECT pg_get_constraintdef(oid) INTO fk_definition FROM pg_constraint WHERE conname='fk_songs_albums_artist';
  IF fk_definition NOT LIKE '%ON DELETE SET NULL (album_id)%' THEN
    RAISE EXCEPTION 'FAIL: legacy composite FK was not retained: %', fk_definition;
  END IF;
  RAISE NOTICE 'PASS: empty T-12C-R16 legacy albums/songs shape reconciles to nine tables and 41 columns';
  RAISE NOTICE 'PASS: existing composite FK definition remains intact';
END $$;
SQL

"${CREATEDB[@]}" melody_legacy_populated
"${PSQL[@]}" -d melody_legacy_populated -q <<'SQL'
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE TABLE public.artists (id uuid PRIMARY KEY, name text NOT NULL, bio text, image_path text);
INSERT INTO public.artists(id,name) VALUES ('10000000-0000-0000-0000-000000000021','Existing Artist');
CREATE TABLE public.albums (id uuid PRIMARY KEY, artist_id uuid NOT NULL);
CREATE TABLE public.songs (id uuid PRIMARY KEY, album_id uuid, artist_id uuid NOT NULL);
ALTER TABLE public.albums ADD CONSTRAINT albums_id_artist_id_key UNIQUE (id, artist_id);
ALTER TABLE public.songs ADD CONSTRAINT fk_songs_albums_artist
  FOREIGN KEY (album_id, artist_id)
  REFERENCES public.albums(id, artist_id)
  ON DELETE SET NULL (album_id);
INSERT INTO public.albums(id,artist_id) VALUES ('30000000-0000-0000-0000-000000000021','10000000-0000-0000-0000-000000000021');
INSERT INTO public.songs(id,album_id,artist_id) VALUES ('40000000-0000-0000-0000-000000000021','30000000-0000-0000-0000-000000000021','10000000-0000-0000-0000-000000000021');
SQL

echo "Checking safe handling of populated legacy tables (required metadata is absent)..."
if "${PSQL[@]}" -d melody_legacy_populated -q -f "$MIGRATION" >"$TMP_ROOT/populated-migration.log" 2>&1; then
  echo "FAIL: migration unexpectedly accepted populated legacy tables without required title/duration/audio_path" >&2
  exit 1
fi
grep -E 'T-15B aborted: albums contains rows with NULL title' "$TMP_ROOT/populated-migration.log" | sed 's#^.*NOTICE: *##' || {
  echo "FAIL: migration did not stop for the expected missing legacy album metadata" >&2
  cat "$TMP_ROOT/populated-migration.log" >&2
  exit 1
}
"${PSQL[@]}" -d melody_legacy_populated -q <<'SQL'
DO $$
DECLARE
  album_rows integer;
  song_rows integer;
  album_columns integer;
  song_columns integer;
BEGIN
  SELECT count(*) INTO album_rows FROM public.albums;
  SELECT count(*) INTO song_rows FROM public.songs;
  SELECT count(*) INTO album_columns FROM information_schema.columns WHERE table_schema='public' AND table_name='albums';
  SELECT count(*) INTO song_columns FROM information_schema.columns WHERE table_schema='public' AND table_name='songs';
  IF album_rows <> 1 OR song_rows <> 1 THEN
    RAISE EXCEPTION 'FAIL: populated legacy rows changed after expected migration refusal (albums %, songs %)', album_rows, song_rows;
  END IF;
  IF album_columns <> 2 OR song_columns <> 3 THEN
    RAISE EXCEPTION 'FAIL: failed migration left partial schema changes (albums cols %, songs cols %)', album_columns, song_columns;
  END IF;
  RAISE NOTICE 'PASS: populated legacy migration refuses missing required metadata and transaction rollback preserves both tables and rows';
END $$;
SQL

"${CREATEDB[@]}" melody_conflicting_constraint
"${PSQL[@]}" -d melody_conflicting_constraint -q <<'SQL'
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE TABLE public.albums (
  id uuid PRIMARY KEY,
  title text NOT NULL,
  artist_id uuid NOT NULL,
  release_year integer,
  cover_path text,
  CONSTRAINT albums_release_year_check
    CHECK (release_year IS NULL OR release_year BETWEEN 0 AND 3000)
);
SQL

echo "Checking same-name, wrong-definition pre-existing constraint..."
if "${PSQL[@]}" -d melody_conflicting_constraint -q -f "$MIGRATION" >"$TMP_ROOT/conflict-migration.log" 2>&1; then
  echo "FAIL: migration accepted same-name wrong constraint" >&2
  exit 1
fi
grep -F 'albums_release_year_check exists with a definition different from the approved 1900–2100 rule' "$TMP_ROOT/conflict-migration.log"
CONFLICT_DEFINITION="$("${PSQL[@]}" -d melody_conflicting_constraint -Atq -c \
  "SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.albums'::regclass AND conname='albums_release_year_check'")"
if [[ "$CONFLICT_DEFINITION" != *"0"* || "$CONFLICT_DEFINITION" != *"3000"* ]]; then
  echo "FAIL: conflicting constraint was unexpectedly changed: $CONFLICT_DEFINITION" >&2
  exit 1
fi
echo "PASS: mismatch rejected and existing constraint preserved: $CONFLICT_DEFINITION"

"${CREATEDB[@]}" melody_constraint_contains_bounds
"${PSQL[@]}" -d melody_constraint_contains_bounds -q <<'SQL'
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE TABLE public.albums (
  id uuid PRIMARY KEY,
  title text NOT NULL,
  artist_id uuid NOT NULL,
  release_year integer,
  cover_path text,
  CONSTRAINT albums_release_year_check
    CHECK (release_year IS NULL OR (release_year BETWEEN 1900 AND 2100 AND release_year <> 2000))
);
SQL
echo "Checking incorrect same-name constraint that contains both approved bounds..."
if "${PSQL[@]}" -d melody_constraint_contains_bounds -q -f "$MIGRATION" >"$TMP_ROOT/bounds-migration.log" 2>&1; then
  echo "FAIL: migration accepted incorrect logical condition containing both bounds" >&2
  exit 1
fi
grep -F 'albums_release_year_check exists with a definition different from the approved 1900–2100 rule' "$TMP_ROOT/bounds-migration.log"
BOUNDS_DEFINITION="$("${PSQL[@]}" -d melody_constraint_contains_bounds -Atq -c \
  "SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.albums'::regclass AND conname='albums_release_year_check'")"
[[ "$BOUNDS_DEFINITION" == *"<> 2000"* ]] || {
  echo "FAIL: second conflicting constraint changed: $BOUNDS_DEFINITION" >&2
  exit 1
}
echo "PASS: non-equivalent expression rejected and original constraint preserved: $BOUNDS_DEFINITION"

prepare_constraint_case() {
  local db="$1"
  "${CREATEDB[@]}" "$db"
  "${PSQL[@]}" -d "$db" -q <<'SQL'
CREATE SCHEMA auth;
CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE TABLE public.artists(id uuid PRIMARY KEY, name text NOT NULL, bio text, image_path text);
CREATE TABLE public.genres(id uuid PRIMARY KEY, name text NOT NULL, description text);
CREATE TABLE public.albums(
 id uuid PRIMARY KEY, title text NOT NULL, artist_id uuid NOT NULL,
 release_year integer, cover_path text,
 CONSTRAINT albums_id_artist_id_key UNIQUE(id,artist_id),
 CONSTRAINT albums_release_year_check CHECK (release_year IS NULL OR release_year BETWEEN 1900 AND 2100)
);
CREATE TABLE public.songs(
 id uuid PRIMARY KEY, title text NOT NULL, artist_id uuid NOT NULL, album_id uuid,
 genre_id uuid, duration integer NOT NULL, audio_path text NOT NULL,
 external_id text, created_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO public.artists(id,name) VALUES ('10000000-0000-0000-0000-000000000091','Regression Artist');
INSERT INTO public.genres(id,name) VALUES ('20000000-0000-0000-0000-000000000091','Regression Genre');
SQL
}

expect_constraint_refusal() {
  local db="$1" name="$2" expected_fragment="$3"
  local before after before_rows after_rows
  before="$("${PSQL[@]}" -d "$db" -Atq -c "SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid=to_regclass('public.'||split_part('$name','.',1)) AND conname=split_part('$name','.',2)")"
  if "${PSQL[@]}" -d "$db" -q -f "$MIGRATION" >"$TMP_ROOT/$db.log" 2>&1; then
    echo "FAIL: migration accepted conflicting $name" >&2; exit 1
  fi
  grep -F 'T-15B aborted:' "$TMP_ROOT/$db.log" >/dev/null || { cat "$TMP_ROOT/$db.log" >&2; exit 1; }
  after="$("${PSQL[@]}" -d "$db" -Atq -c "SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid=to_regclass('public.'||split_part('$name','.',1)) AND conname=split_part('$name','.',2)")"
  before_rows="$("${PSQL[@]}" -d "$db" -Atq -c 'SELECT (SELECT count(*) FROM public.artists)+(SELECT count(*) FROM public.genres)+(SELECT count(*) FROM public.albums)+(SELECT count(*) FROM public.songs)')"
  after_rows="$("${PSQL[@]}" -d "$db" -Atq -c 'SELECT (SELECT count(*) FROM public.artists)+(SELECT count(*) FROM public.genres)+(SELECT count(*) FROM public.albums)+(SELECT count(*) FROM public.songs)')"
  [[ "$before" == "$after" && "$after" == *"$expected_fragment"* && "$before_rows" == "$after_rows" ]] || {
    echo "FAIL: conflicting constraint/data changed for $name; before=[$before], after=[$after], rows=$before_rows/$after_rows" >&2; exit 1;
  }
  echo "PASS: $name rejected and preserved: $after"
}

prepare_constraint_case melody_bad_fk_target
"${PSQL[@]}" -d melody_bad_fk_target -q -c 'ALTER TABLE public.songs ADD CONSTRAINT songs_artist_id_fkey FOREIGN KEY(artist_id) REFERENCES public.genres(id) ON DELETE RESTRICT'
expect_constraint_refusal melody_bad_fk_target songs.songs_artist_id_fkey 'REFERENCES genres(id) ON DELETE RESTRICT'

prepare_constraint_case melody_bad_fk_action
"${PSQL[@]}" -d melody_bad_fk_action -q -c 'ALTER TABLE public.songs ADD CONSTRAINT songs_artist_id_fkey FOREIGN KEY(artist_id) REFERENCES public.artists(id) ON DELETE CASCADE'
expect_constraint_refusal melody_bad_fk_action songs.songs_artist_id_fkey 'REFERENCES artists(id) ON DELETE CASCADE'

prepare_constraint_case melody_bad_composite_columns
"${PSQL[@]}" -d melody_bad_composite_columns -q -c 'ALTER TABLE public.albums ADD CONSTRAINT albums_reverse_key UNIQUE(artist_id,id); ALTER TABLE public.songs ADD CONSTRAINT fk_songs_albums_artist FOREIGN KEY(artist_id,album_id) REFERENCES public.albums(artist_id,id) ON DELETE SET NULL(album_id)'
expect_constraint_refusal melody_bad_composite_columns songs.fk_songs_albums_artist 'FOREIGN KEY (artist_id, album_id)'

prepare_constraint_case melody_bad_composite_setcols
"${PSQL[@]}" -d melody_bad_composite_setcols -q -c 'ALTER TABLE public.songs ADD CONSTRAINT fk_songs_albums_artist FOREIGN KEY(album_id,artist_id) REFERENCES public.albums(id,artist_id) ON DELETE SET NULL'
expect_constraint_refusal melody_bad_composite_setcols songs.fk_songs_albums_artist 'ON DELETE SET NULL'

"${CREATEDB[@]}" melody_bad_pk_order
"${PSQL[@]}" -d melody_bad_pk_order -q <<'SQL'
CREATE SCHEMA auth; CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE TABLE public.artists(id uuid PRIMARY KEY,name text NOT NULL,bio text,image_path text);
CREATE TABLE public.genres(id uuid PRIMARY KEY,name text NOT NULL,description text);
CREATE TABLE public.albums(id uuid NOT NULL,title text NOT NULL,artist_id uuid NOT NULL,release_year integer,cover_path text,
 CONSTRAINT albums_pkey PRIMARY KEY(artist_id,id), CONSTRAINT albums_id_artist_id_key UNIQUE(id,artist_id),
 CONSTRAINT albums_release_year_check CHECK(release_year IS NULL OR release_year BETWEEN 1900 AND 2100));
CREATE TABLE public.songs(id uuid PRIMARY KEY,title text NOT NULL,artist_id uuid NOT NULL,album_id uuid,genre_id uuid,duration integer NOT NULL,audio_path text NOT NULL,external_id text,created_at timestamptz NOT NULL DEFAULT now());
SQL
expect_constraint_refusal melody_bad_pk_order albums.albums_pkey 'PRIMARY KEY (artist_id, id)'

prepare_constraint_case melody_bad_unique_order
"${PSQL[@]}" -d melody_bad_unique_order -q -c 'ALTER TABLE public.albums ADD CONSTRAINT albums_artist_id_title_key UNIQUE(title,artist_id)'
expect_constraint_refusal melody_bad_unique_order albums.albums_artist_id_title_key 'UNIQUE (title, artist_id)'

"${CREATEDB[@]}" melody_missing_constraint
"${PSQL[@]}" -d melody_missing_constraint -q <<'SQL'
CREATE SCHEMA auth; CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE TABLE public.playlists(id uuid, user_id uuid, name text, description text, cover_path text);
SQL
"${PSQL[@]}" -d melody_missing_constraint -q -f "$MIGRATION"
"${PSQL[@]}" -d melody_missing_constraint -q <<'SQL'
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.playlists'::regclass AND conname='playlists_pkey' AND contype='p' AND conkey=ARRAY[(SELECT attnum FROM pg_attribute WHERE attrelid='public.playlists'::regclass AND attname='id')]::smallint[]) THEN RAISE EXCEPTION 'FAIL: missing playlist PK not reconciled'; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.playlists'::regclass AND conname='playlists_user_id_fkey' AND confrelid='public.users'::regclass AND confdeltype='c') THEN RAISE EXCEPTION 'FAIL: missing playlist FK not reconciled'; END IF;
 RAISE NOTICE 'PASS: missing PK and FK added to existing playlists table';
END $$;
SQL

"${CREATEDB[@]}" melody_not_null_conflict
"${PSQL[@]}" -d melody_not_null_conflict -q <<'SQL'
CREATE SCHEMA auth; CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE TABLE public.artists(id uuid PRIMARY KEY,name text,bio text,image_path text);
INSERT INTO public.artists(id,name) VALUES ('10000000-0000-0000-0000-000000000092',NULL);
SQL
if "${PSQL[@]}" -d melody_not_null_conflict -q -f "$MIGRATION" >"$TMP_ROOT/not-null.log" 2>&1; then echo 'FAIL: NULL row did not block NOT NULL reconciliation' >&2; exit 1; fi
grep -F 'artists.name contains NULL values' "$TMP_ROOT/not-null.log"
"${PSQL[@]}" -d melody_not_null_conflict -q -c "DO \$\$ BEGIN IF NOT EXISTS(SELECT 1 FROM public.artists WHERE id='10000000-0000-0000-0000-000000000092' AND name IS NULL) THEN RAISE EXCEPTION 'FAIL: original NULL row changed'; END IF; IF (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.artists'::regclass AND attname='name') THEN RAISE EXCEPTION 'FAIL: NOT NULL partially applied'; END IF; RAISE NOTICE 'PASS: NULL row and nullable schema preserved after refusal'; END \$\$"

prepare_index_case() {
  local db="$1"
  "${CREATEDB[@]}" "$db"
  "${PSQL[@]}" -d "$db" -q -c 'CREATE SCHEMA auth; CREATE TABLE auth.users(id uuid PRIMARY KEY); CREATE TABLE public.artists(id uuid PRIMARY KEY,name text NOT NULL,bio text,image_path text);'
}
expect_index_refusal() {
  local db="$1" before after
  before="$("${PSQL[@]}" -d "$db" -Atq -c "SELECT pg_get_indexdef(to_regclass('public.artists_name_lower_uidx'))")"
  if "${PSQL[@]}" -d "$db" -q -f "$MIGRATION" >"$TMP_ROOT/$db.log" 2>&1; then echo "FAIL: migration accepted conflicting index in $db" >&2; exit 1; fi
  grep -F 'unique index public.artists_name_lower_uidx has an incorrect' "$TMP_ROOT/$db.log" >/dev/null || { cat "$TMP_ROOT/$db.log" >&2; exit 1; }
  after="$("${PSQL[@]}" -d "$db" -Atq -c "SELECT pg_get_indexdef(to_regclass('public.artists_name_lower_uidx'))")"
  [[ "$before" == "$after" ]] || { echo "FAIL: conflicting index changed: $before -> $after" >&2; exit 1; }
  echo "PASS: conflicting unique index rejected and preserved: $after"
}

prepare_index_case melody_bad_index_expression
"${PSQL[@]}" -d melody_bad_index_expression -q -c 'CREATE UNIQUE INDEX artists_name_lower_uidx ON public.artists(lower(bio))'
expect_index_refusal melody_bad_index_expression

prepare_index_case melody_bad_index_unique
"${PSQL[@]}" -d melody_bad_index_unique -q -c 'CREATE INDEX artists_name_lower_uidx ON public.artists(lower(name))'
expect_index_refusal melody_bad_index_unique

prepare_index_case melody_missing_unique_index
"${PSQL[@]}" -d melody_missing_unique_index -q -c 'CREATE TABLE public.genres(id uuid PRIMARY KEY,name text NOT NULL,description text)'
"${PSQL[@]}" -d melody_missing_unique_index -q -f "$MIGRATION"
"${PSQL[@]}" -d melody_missing_unique_index -q -c "DO \$\$ DECLARE i pg_index%ROWTYPE; BEGIN SELECT * INTO i FROM pg_index WHERE indexrelid='public.artists_name_lower_uidx'::regclass; IF NOT i.indisunique OR NOT i.indisvalid OR i.indpred IS NOT NULL OR i.indnkeyatts<>1 OR pg_get_indexdef(i.indexrelid,1,true)<>'lower(name)' THEN RAISE EXCEPTION 'FAIL: missing expression index not reconciled'; END IF; RAISE NOTICE 'PASS: missing unique expression index added and catalog definition verified'; END \$\$"

echo "PASS: disposable foundation migration, constraint suite, idempotency, and legacy reconciliation"
echo "BLOCKER: populated legacy albums/songs require approved data mapping before this migration can proceed; migration does not fabricate values"
echo "PASS: temporary PostgreSQL cluster used a private Unix socket and no TCP listener"
