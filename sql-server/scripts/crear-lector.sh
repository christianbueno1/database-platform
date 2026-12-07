#!/usr/bin/env bash
# Crea (o amplía) un usuario de SOLO LECTURA en SQL Server.
# Pide la contraseña nueva sin mostrarla, valida los datos y pide confirmación.
#
# Uso:
#   ./crear-lector.sh -S localhost,1433 -U sa -l ia_lectura -d ZofraHub
#   ./crear-lector.sh -l ia_lectura -d LOGIS -d LOGIS_AUDIT     # usa SQLCMDSERVER/SQLCMDUSER
#   ./crear-lector.sh -l ia_lectura -d LOGIS -n                 # sin VIEW DEFINITION
#
# La contraseña del administrador se toma de SQLCMDPASSWORD o se pide.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQL_FILE="$SCRIPT_DIR/crear-lector.sql"

SERVER="${SQLCMDSERVER:-}"
ADMIN="${SQLCMDUSER:-}"
LOGIN=""
DBS=()
VIEWDEF=1
NEW_PWD=""

usage() {
  cat <<EOF
Uso: $(basename "$0") -l <login> -d <base> [-d <base> ...] [-S servidor,puerto] [-U admin] [-n]

  -l  Nombre del login de solo lectura a crear (ej. ia_lectura)
  -d  Base de datos a la que dar acceso (se puede repetir)
  -S  Servidor (por defecto: \$SQLCMDSERVER)
  -U  Usuario administrador (por defecto: \$SQLCMDUSER)
  -n  No conceder VIEW DEFINITION (no podrá ver el código de SP y vistas)
  -h  Ayuda
EOF
}

die() { echo "Error: $*" >&2; exit 1; }

cleanup() { unset NEW_PWD NEW_PWD2 PWD_SQL; }
trap cleanup EXIT

while getopts ":S:U:l:d:nh" opt; do
  case $opt in
    S) SERVER=$OPTARG ;;
    U) ADMIN=$OPTARG ;;
    l) LOGIN=$OPTARG ;;
    d) DBS+=("$OPTARG") ;;
    n) VIEWDEF=0 ;;
    h) usage; exit 0 ;;
    :) die "la opción -$OPTARG necesita un valor" ;;
    *) usage; exit 1 ;;
  esac
done

# --- Validaciones -----------------------------------------------------------
command -v sqlcmd >/dev/null || die "sqlcmd no está instalado"
[[ -f $SQL_FILE ]]           || die "no se encuentra $SQL_FILE"
[[ -n $SERVER ]]             || die "falta el servidor (-S o SQLCMDSERVER)"
[[ -n $ADMIN ]]              || die "falta el usuario administrador (-U o SQLCMDUSER)"
[[ -n $LOGIN ]]              || { usage; die "falta el login (-l)"; }
(( ${#DBS[@]} > 0 ))         || { usage; die "falta al menos una base (-d)"; }

# Nombres solo con caracteres seguros: evita romper los [corchetes] del SQL
[[ $LOGIN =~ ^[A-Za-z][A-Za-z0-9_]{2,63}$ ]] \
  || die "login inválido: usa letras, números y _ (3-64 caracteres, empieza con letra)"
for db in "${DBS[@]}"; do
  [[ $db =~ ^[A-Za-z0-9_.-]{1,128}$ ]] || die "nombre de base inválido: $db"
done

# Contraseña del administrador
if [[ -z ${SQLCMDPASSWORD:-} ]]; then
  read -rs -p "Password de $ADMIN@$SERVER: " SQLCMDPASSWORD && echo
  export SQLCMDPASSWORD
fi

run_sql() { sqlcmd -S "$SERVER" -U "$ADMIN" -C -b "$@"; }

# --- ¿El login ya existe? ---------------------------------------------------
exists=$(run_sql -h -1 -W -Q "SET NOCOUNT ON; SELECT CASE WHEN SUSER_ID(N'$LOGIN') IS NULL THEN 0 ELSE 1 END;" \
         | tr -d '[:space:]') || die "no se pudo conectar a $SERVER como $ADMIN"

if [[ $exists == 1 ]]; then
  echo "El login '$LOGIN' ya existe: solo se añadirá acceso a las bases indicadas."
else
  # Contraseña nueva, pedida dos veces
  read -rs -p "Nueva password para $LOGIN: " NEW_PWD && echo
  read -rs -p "Repite la password: " NEW_PWD2 && echo
  [[ $NEW_PWD == "$NEW_PWD2" ]] || die "las contraseñas no coinciden"
  (( ${#NEW_PWD} >= 12 ))       || die "la contraseña debe tener al menos 12 caracteres"
fi

# Escapar comillas simples para el literal SQL: '  ->  ''
PWD_SQL=${NEW_PWD//\'/\'\'}

# --- Confirmación -----------------------------------------------------------
echo
echo "Servidor : $SERVER (como $ADMIN)"
echo "Login    : $LOGIN $([[ $exists == 1 ]] && echo '(existente)' || echo '(nuevo)')"
echo "Bases    : ${DBS[*]}"
echo "Permisos : db_datareader$([[ $VIEWDEF == 1 ]] && echo ' + VIEW DEFINITION') + DENY escritura/EXECUTE/ALTER"
read -r -p "¿Continuar? [s/N] " ok
[[ $ok =~ ^[sS]$ ]] || { echo "Cancelado."; exit 0; }

# --- Ejecución --------------------------------------------------------------
for db in "${DBS[@]}"; do
  echo "--> $db"
  run_sql -i "$SQL_FILE" \
    -v Login="$LOGIN" Pwd="$PWD_SQL" Db="$db" ViewDef="$VIEWDEF" \
    || die "falló la configuración en $db (las bases anteriores ya quedaron configuradas)"
done

# --- Verificación (solo si acabamos de crear el login) ----------------------
if [[ $exists != 1 ]]; then
  echo
  echo "Verificando como $LOGIN..."
  SQLCMDPASSWORD="$NEW_PWD" sqlcmd -S "$SERVER" -U "$LOGIN" -C -d "${DBS[0]}" --ascii -Q "
SET NOCOUNT ON;
SELECT SUSER_SNAME() AS login, IS_SRVROLEMEMBER('sysadmin') AS es_sysadmin,
       IS_MEMBER('db_datareader') AS lector, IS_MEMBER('db_datawriter') AS escritor;"
fi

echo "Listo."