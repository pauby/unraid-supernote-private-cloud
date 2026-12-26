#!/bin/bash
# Creates a .env file from Supernote containers you already have.
# It only reads your containers. It does not stop, change, or remove them.
#
# Usage: bash import-existing.sh [output file]

out="${1:-/mnt/user/appdata/supernote/supernote.env}"
db=supernote-mariadb; redis=supernote-redis; svc=supernote-service; lib=supernote-notelib
stop=0
problem() { echo "STOP: $*" >&2; stop=1; }
note()    { echo "NOTE: $*" >&2; }

exists() { docker container inspect "$1" >/dev/null 2>&1; }
docker info >/dev/null 2>&1 || { echo "STOP: Docker is not running" >&2; exit 1; }
for c in $db $redis; do exists $c || problem "container $c was not found"; done
exists $lib || note "$lib was not found. That is fine, because it has no settings."
hassvc=1
exists $svc || { hassvc=0; note "$svc was not found, so its settings are taken from the other containers."; }
[ $stop = 1 ] && exit 1

getenv() { docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$1" | sed -n "s/^$2=//p" | head -1; }
mount()  { docker inspect -f '{{range .Mounts}}{{if eq .Destination "'"$2"'"}}{{.Type}} {{.Source}}{{end}}{{end}}' "$1"; }
port()   { docker inspect -f '{{range $p, $b := .HostConfig.PortBindings}}{{if eq $p "'"$1"'/tcp"}}{{range $b}}{{println .HostPort}}{{end}}{{end}}{{end}}' $svc | head -1; }
quote()  { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/\\\\'/g")"; }

root=$(getenv $db MYSQL_ROOT_PASSWORD); [ -n "$root" ] || root=$(getenv $db MARIADB_ROOT_PASSWORD)
if [ $hassvc = 1 ]; then
  user=$(getenv $svc MYSQL_USER); pass=$(getenv $svc MYSQL_PASSWORD)
  name=$(getenv $svc MYSQL_DATABASE); rpass=$(getenv $svc REDIS_PASSWORD)
fi
[ -n "$user" ] || user=$(getenv $db MYSQL_USER);         [ -n "$user" ] || user=$(getenv $db MARIADB_USER)
[ -n "$pass" ] || pass=$(getenv $db MYSQL_PASSWORD);     [ -n "$pass" ] || pass=$(getenv $db MARIADB_PASSWORD)
[ -n "$name" ] || name=$(getenv $db MYSQL_DATABASE);     [ -n "$name" ] || name=$(getenv $db MARIADB_DATABASE)
[ -n "$rpass" ] || rpass=$(docker inspect -f '{{range .Config.Cmd}}{{println .}}{{end}}' $redis | sed -n '/^--requirepass$/{n;p;q}')
[ -n "$rpass" ] || rpass=$(getenv $redis REDIS_PASSWORD)
[ -n "$user" ] && [ -n "$pass" ] || problem "the database user or password was not found"
[ -n "$rpass" ] || problem "the Redis password was not found"
if [ -z "$root" ]; then
  root=not-used-by-an-existing-database
  note "no database root password was found, so a placeholder is used. An existing database ignores it."
fi

m=$(mount $db /var/lib/mysql)
case "$m" in
  bind\ *) dbpath=${m#bind } ;;
  *) problem "your database is stored inside Docker, not in a folder. Do not remove $db" ;;
esac
if [ $hassvc = 1 ]; then
  m=$(mount $svc /home/supernote/data)
  case "$m" in
    bind\ *) notes=${m#bind } ;;
    *) problem "your notes are stored inside Docker, not in a folder. Do not remove $svc" ;;
  esac
else
  notes=/mnt/user/appdata/supernote/supernote_data
  if [ -n "$(ls -A "$notes" 2>/dev/null)" ]; then note "using the notes in $notes"
  else problem "no notes were found in $notes"; fi
fi
m=$(mount $redis /data)
case "$m" in
  bind\ *) redispath=${m#bind } ;;
  *) redispath=/mnt/user/appdata/supernote/redis
     note "Redis data is not in a folder, so Redis starts empty. You may need to sign in again." ;;
esac
m=""
[ $hassvc = 1 ] && m=$(mount $svc /home/supernote/recycle)
case "$m" in
  bind\ */recycle) sndata=${m#bind }; sndata=${sndata%/recycle} ;;
  *) sndata=/mnt/user/appdata/supernote/sndata; [ $hassvc = 1 ] && note "the recycle folder was not found, so $sndata is used" ;;
esac
m=$(mount $db /docker-entrypoint-initdb.d/supernotedb.sql)
case "$m" in
  bind\ *) sql=${m#bind } ;;
  *) sql=/mnt/user/appdata/supernote/supernotedb.sql ;;
esac
[ -s "$sql" ] && [ -f "$sql" ] || note "$sql is missing. Download it before you start the stack (see the README)."

for v in DOMAIN_NAME SSL_CERT_NAME SSL_KEY_NAME; do
  [ $hassvc = 1 ] && [ -n "$(getenv $svc $v)" ] && note "$v is set on $svc but is not copied. See the HTTPS section of the README."
done
# The real version, even if the container was created from mariadb:latest
dbver=$(getenv $db MARIADB_VERSION | sed -nE 's/^([0-9]+:)?([0-9]+\.[0-9]+\.[0-9]+).*/\2/p')
if [ -n "$dbver" ]; then note "your database stays on its current version, MariaDB $dbver"
else problem "the MariaDB version was not found. Ask for help before you switch"; fi
[ $stop = 1 ] && { echo "No file was written." >&2; exit 1; }

saved=/mnt/user/appdata/supernote/supernote-service-settings.json
if [ $hassvc = 1 ]; then
  http=$(port 8080); https=$(port 443); sync=$(port 18072)
elif [ -s "$saved" ]; then
  savedport() { php -r '$c = json_decode(file_get_contents($argv[1]), true); echo $c[0]["HostConfig"]["PortBindings"]["$argv[2]/tcp"][0]["HostPort"] ?? "";' "$saved" "$1"; }
  http=$(savedport 8080); https=$(savedport 443); sync=$(savedport 18072)
  note "ports were read from $saved"
fi
umask 077
cat > "$out" <<EOF || exit 1
MARIADB_VERSION=$dbver
MYSQL_ROOT_PASSWORD=$(quote "$root")
MYSQL_DATABASE=$(quote "${name:-supernotedb}")
MYSQL_USER=$(quote "$user")
MYSQL_PASSWORD=$(quote "$pass")
REDIS_PASSWORD=$(quote "$rpass")

HTTP_PORT=${http:-19072}
HTTPS_PORT=${https:-19443}
SYNC_PORT=${sync:-18072}

NOTES_PATH=$(quote "$notes")
SNDATA_PATH=$(quote "$sndata")
MARIADB_PATH=$(quote "$dbpath")
REDIS_PATH=$(quote "$redispath")
SQL_FILE=$(quote "$sql")
EOF
[ $hassvc = 0 ] && note "check the web portal port, HTTP_PORT=${http:-19072}. If you used another one, change it in $out."
echo "Settings saved to $out. It contains your passwords, so keep it private."
