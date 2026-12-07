## Instrucciones
```bash
# user=sa
read -s -p "Password: " SQLCMDPASSWORD && echo && export SQLCMDPASSWORD

# 1. Variables de entorno del sistema (la más cómoda para repetir comandos)
export SQLCMDSERVER="localhost,1433"
export SQLCMDUSER="sa"
read -s -p "Password: " SQLCMDPASSWORD && echo && export SQLCMDPASSWORD
#
# revisar acceso a la base de datos
sqlcmd -C --ascii -Q "
SELECT name, state_desc, HAS_DBACCESS(name) AS tiene_acceso
FROM sys.databases
ORDER BY name;"

# interactive
sqlcmd -C -S localhost,1433 -U sa -C -d ZofraHub
sqlcmd -C --ascii -d ZofraHub


# permisos
# ejecutar script
# revisar permisos del usuario actual
sqlcmd -S localhost,1433 -U sa -C --ascii -i sql-server/scripts/mis-permisos.sql
sqlcmd -C --ascii -i sql-server/scripts/mis-permisos.sql

# new user
# password del nuevo usuario
read -rs -p "Password para soporte_ro: " P && echo && export P`1
#
# supp_ro, soporte_ro, usr_supp_r
# login, password y database
sqlcmd -S localhost,1433 -U sa -C -i sql-server/scripts/crear-lector.sql \
       -v Login="soporte_ro" Pwd="$P" Db="ZofraHub"
sqlcmd -C -i sql-server/scripts/crear-lector.sql \
       -v Login="soporte_ro" Pwd="$P" Db="ZofraHub"


# revisar permisos
# Solo un login (acepta patrones LIKE, p. ej. "soporte%")
sqlcmd -C -W -s " | " -i sql-server/scripts/revisar-permisos.sql -v Login="soporte_ro"
sqlcmd -C --ascii -i sql-server/scripts/revisar-permisos.sql -v Login="soporte_ro"
sqlcmd -C --ascii -i sql-server/scripts/revisar-permisos.sql -v Login="sa"
#
# Todos los logins
sqlcmd -C -W -s " | " -i sql-server/scripts/revisar-permisos.sql -v Login="%"
sqlcmd -C --ascii -i sql-server/scripts/revisar-permisos.sql -v Login="%"


# create new user de solo lectura
# shell scripts
# instalacion y uso
chmod +x sql-server/scripts/crear-lector.sh
#
# login, password y database
# En tu Docker (SQLCMDPASSWORD de sa ya está exportada)
./sql-server/scripts/crear-lector.sh -S localhost,1433 -U sa -l soporte_ro -d ZofraHub
#
# Varias bases a la vez, o ampliar un login que ya existe
./sql-server/scripts/crear-lector.sh -S localhost,1433 -U sa -l soporte_ro -d ZofraHub -d master
#
./sql-server/scripts/crear-lector.sh -l soporte_ro -d ZofraHub
./sql-server/scripts/crear-lector.sh -l soporte_ro -d ZFPGP

#
# GP simulado
cd sql-server/labs/gp-simulado/
for f in 01-esquema.sql 02-datos.sql 03-procedimientos.sql 04-emitir.sql; do
  echo "== $f"
  sqlcmd -S localhost,1433 -U sa -C -b --ascii -i "$f" || break
done


# workflow de soporte
sqlcmd -C --ascii -Q "SELECT * FROM ZFPGP.dbo.SOP10100 WHERE SOPNUMBE = '001-001-000000125';"
sqlcmd -C --ascii -Q "SELECT * FROM ZFPGP.dbo.SOP10100 WHERE SOPNUMBE = '001-001-000000124';"
