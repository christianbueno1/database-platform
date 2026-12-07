## Instrucciones
```bash
# user=sa
read -s -p "Password: " SQLCMDPASSWORD && echo && export SQLCMDPASSWORD

# ejecutar script
sqlcmd -S localhost,1433 -U sa -C --ascii -i sql-server/scripts/mis-permisos.sql

# new user
# password del nuevo usuario
read -rs -p "Password para soporte_ro: " P && echo && export P`1
#
# supp_ro, soporte_ro, usr_supp_r

sqlcmd -S localhost,1433 -U sa -C -i sql-server/scripts/crear-lector.sql \
       -v Login="soporte_ro" Pwd="$P" Db="ZofraHub"

# shell scripts
# instalacion y uso
chmod +x sql-server/scripts/crear-lector.sh

# En tu Docker (SQLCMDPASSWORD de sa ya está exportada)
./sql-server/scripts/crear-lector.sh -S localhost,1433 -U sa -l soporte_ro -d ZofraHub

# Varias bases a la vez, o ampliar un login que ya existe
./sql-server/scripts/crear-lector.sh -S localhost,1433 -U sa -l soporte_ro -d ZofraHub -d master