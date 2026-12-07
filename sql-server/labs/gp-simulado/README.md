# Laboratorio: Dynamics GP simulado (ZFPGP)

Base de práctica que imita una base de empresa de Dynamics GP, con facturación
electrónica integrada con EIKON (simulado). Sirve para practicar soporte:
encontrar datos mal ingresados, entender en qué tablas vive cada cosa y
corregir directamente en la base de forma segura.

> **Solo para el entorno local.** `01-esquema.sql` borra y recrea `ZFPGP`, y se
> niega a ejecutarse si el servidor no es Developer Edition.

## Montaje

Desde `sql-server/labs/gp-simulado/`:

```bash
for f in 01-esquema.sql 02-datos.sql 03-procedimientos.sql 04-emitir.sql; do
  echo "== $f"
  sqlcmd -S localhost,1433 -U sa -C -b --ascii -i "$f" || break
done
```

Para volver a empezar desde cero, ejecuta el mismo bucle.

Para diagnosticar con un usuario de **solo lectura**, como en la vida real:

```bash
../../scripts/crear-lector.sh -S localhost,1433 -U sa -l soporte_ro -d ZFPGP
```

Hay que repetirlo cada vez que recrees la base. El login se conserva y solo se
vuelve a crear el usuario dentro de `ZFPGP`.

## Modelo

| Tabla | Origen | Contenido |
|---|---|---|
| `RM00101` | GP | Clientes. `TXRGNNUM` = RUC/cédula, `USERDEF1` = tipo de identificación SRI |
| `SY01200` | GP | Correos (`INET1`), enlazados por `Master_Type='CUS'` + `Master_ID` |
| `IV00101` | GP | Servicios |
| `SOP10100` | GP | Cabecera de facturas (`SOPTYPE=3`). `SOPNUMBE` = `estab-ptoEmi-secuencial` |
| `SOP10200` | GP | Líneas de factura |
| `SOP10105` | GP | Impuestos por línea (IVA 15 %) |
| `ZFP_FE_Config` | Propia | Datos de la empresa emisora |
| `ZFP_FE_Documentos` | Propia | Integración con EIKON: XML, estado y mensaje |

| Procedimiento | Qué hace |
|---|---|
| `zfp_FE_GenerarXml @SOPNUMBE` | Arma el XML y lo deja `ENVIADO`. **No valida nada** |
| `zfp_EIKON_Procesar` | Simula a EIKON: `AUTORIZADO` o `RECHAZADO` con mensaje |
| `zfp_FE_EmitirPendientes` | Job: genera todo lo no enviado y llama a EIKON |

Para **reenviar** una factura después de corregirla:

```sql
EXEC dbo.zfp_FE_GenerarXml @SOPNUMBE = '001-001-000000126';
EXEC dbo.zfp_EIKON_Procesar;
```

Para ver dónde quedó todo:

```sql
SELECT RTRIM(SOPNUMBE) AS factura, Estado, Intentos, MensajeEikon
FROM dbo.ZFP_FE_Documentos ORDER BY SOPNUMBE;
```

## Reglas de trabajo (las mismas que en producción)

1. **Diagnostica con `soporte_ro`.** Solo usa `sa` para corregir.
2. **Mira antes de tocar**: haz un `SELECT` con el mismo `WHERE` que usará el `UPDATE`.
3. **Respalda** las filas que vas a cambiar: `SELECT * INTO bk_<tabla>_<fecha> FROM ... WHERE ...`.
4. **Corrige dentro de una transacción**: `BEGIN TRAN`, el cambio, verificar, y `COMMIT` o `ROLLBACK`.
5. **Documenta** cada caso: qué pasó, la causa, el script que usaste y cómo lo verificaste.

## Tickets

### Ticket 1: "No encuentro la factura 125"

> *De: Facturación.* La factura 125 de María Fernanda López salió rechazada.
> Quise buscarla en el sistema para revisarla y no aparece. La 124, que hice
> justo antes, salió bien. La clienta necesita su factura hoy.

### Ticket 2: "Las facturas de los clientes nuevos no salen"

> *De: Facturación.* Esta semana creamos varios clientes nuevos y ninguna de
> sus facturas se autoriza: Importadora del Pacífico, Logística Rápida,
> Transportes El Cóndor, Agroexport Sur, Carlos Mendoza y Naviera Costa Azul.
> Los clientes antiguos facturan normal.

Cada cliente tiene un problema distinto, y uno de ellos tiene **dos**.

### Ticket 3 (preventivo): "Que no vuelva a pasar"

> *De: Jefatura de Sistemas.* Necesitamos una consulta que podamos ejecutar
> cada mañana para detectar clientes con datos que harán fallar la factura
> electrónica, **antes** de que facturen.

Guárdala como script reutilizable, por ejemplo en `scripts/gp/validar-clientes.sql`.

<details>
<summary>Pistas (ábrelas solo si te atascas)</summary>

- Ticket 1: `WHERE SOPNUMBE = '...'` compara de forma exacta. Prueba con `LIKE` y mira `DATALENGTH`.
  Después pregúntate en cuántas tablas vive ese número.
- Ticket 2: el mensaje de EIKON dice qué etiqueta del XML falló. Busca en
  `zfp_FE_GenerarXml` de qué tabla y columna sale cada etiqueta
  (`sp_helptext 'dbo.zfp_FE_GenerarXml'`).
- Encierra los valores entre corchetes, `'[' + campo + ']'`, para ver los espacios.

</details>

## Diferencias con GP real

- En GP real, `SOP10100` guarda **su propia copia** del nombre y la dirección del cliente.
  Corregir `RM00101` no corrige facturas ya ingresadas. Aquí el XML lee del maestro de clientes.
  Averigua cómo lo hace el SP real de ZOFRAPORT.
- Las facturas contabilizadas pasan a `SOP30200`/`SOP30300` y generan registros en cuentas por cobrar
  (`RM20101`) y contabilidad. Aquí solo existen las tablas "en trabajo".
- El tipo de identificación en `USERDEF1` y el correo en `SY01200.INET1` son supuestos de este laboratorio.
  Confirma en qué campos los guarda la implementación real.
- Los mensajes `[EIKON-SIM]` son inventados. Los reales de EIKON o del SRI tendrán otro formato.
