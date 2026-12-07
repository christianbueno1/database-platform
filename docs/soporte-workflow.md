El orden sirve para cualquier ticket de base de datos: **entender, confirmar, medir el alcance, decidir, corregir, verificar y cerrar**. Para este ticket, paso a paso:

## 0. Registrar el ticket antes de tocar nada

Crea la carpeta del caso en el repo:
```bash
mkdir -p casos/2026-12-06-factura-125
```
Dentro, un `README.md` con: quién reporta, qué dice exactamente, la urgencia ("la clienta necesita su factura hoy") y la hora.

Si hubiera dudas, pregúntale a quien reportó cuál es el número exacto, cómo buscó la factura y qué mensaje vio. Aquí el ticket ya da bastante.

## 1. Reproducir el problema (con `soporte_ro`)

Busca la factura exactamente como lo haría el usuario:
```sql
SELECT * FROM SOP10100 WHERE SOPNUMBE = '001-001-000000125';
SELECT * FROM SOP10100 WHERE SOPNUMBE = '001-001-000000124';
```
Si la 125 no aparece y la 124 sí, el problema está confirmado. Anota los dos resultados en el caso.

## 2. Ampliar la búsqueda

Busca sin exigir coincidencia exacta y muestra los valores entre corchetes, para que se vean los caracteres "invisibles":
```sql
SELECT '[' + RTRIM(SOPNUMBE) + ']' AS numero, LEN(SOPNUMBE) AS largo, CUSTNAME, USER2ENT, DOCDATE
FROM SOP10100 WHERE SOPNUMBE LIKE '%000125%';
```
Compara el largo con el de la 124. Después revisa qué dijo EIKON:
```sql
SELECT '[' + RTRIM(SOPNUMBE) + ']', Estado, Intentos, MensajeEikon
FROM ZFP_FE_Documentos WHERE SOPNUMBE LIKE '%000125%';
```
Con estas dos consultas deberías poder explicar **la causa** en una frase.

## 3. Medir el alcance

Antes de pensar en la solución, responde tres preguntas:
- **¿En qué tablas aparece ese número?** Usa el script de búsqueda dinámica de `SOLUCIONES.md`, o busca tú las tablas que tengan la columna `SOPNUMBE` en `sys.columns`.
- **¿Ya existe el número correcto en alguna tabla?** Si existiera, renombrar chocaría con la clave primaria, y el problema sería otro: una factura duplicada.
- **¿El documento ya está autorizado por el SRI o contabilizado?** Aquí no (está `RECHAZADO` y solo existe en las tablas "en trabajo"). Si estuviera autorizado, **no se podría renombrar**: habría que anularlo y emitir una nota de crédito. Esa es la pregunta más importante en la vida real.

## 4. Decidir y pedir autorización

Escribe en el caso las opciones posibles:
- **a)** Renombrar el número en todas las tablas y reenviar.
- **b)** Anular el documento y volver a ingresarlo desde GP.

Anota cuál recomiendas y por qué. En ZOFRAPORT, modificar el número de un documento tributario es algo que debe aprobar tu jefe o Contabilidad. Practica este paso: deja escrito quién lo aprobaría.

## 5. Preparar el script de corrección

Guárdalo como `casos/2026-12-06-factura-125/fix.sql`, sin ejecutarlo todavía. Debe tener, en este orden:
1. **Respaldo** de las filas afectadas, con `SELECT INTO bk_...`.
2. `BEGIN TRAN`.
3. Un `UPDATE` por tabla, cada uno con un comentario del número de filas que esperas que afecte.
4. Una consulta de **verificación**.
5. `-- COMMIT` y `-- ROLLBACK`, comentados, para decidir a mano.

## 6. Ejecutar (con `sa`)

Usa una sesión interactiva, no `-i`, para poder ver cada resultado antes de confirmar:
```bash
sqlcmd -S localhost,1433 -U sa -C -d ZFPGP
```
Pega el script bloque por bloque. Si cada `UPDATE` afectó el número de filas esperado y la verificación salió bien, haz `COMMIT`. Si algo no cuadra, `ROLLBACK`.

## 7. Verificar que el problema se resolvió

No basta con haber cambiado los datos: hay que comprobar que la factura sale.
```sql
EXEC dbo.zfp_FE_GenerarXml @SOPNUMBE = '001-001-000000125';
EXEC dbo.zfp_EIKON_Procesar;
SELECT Estado, Intentos, ClaveAcceso FROM ZFP_FE_Documentos WHERE SOPNUMBE = '001-001-000000125';
```
Repite también la búsqueda del paso 1: ahora sí debe encontrar la factura.

## 8. Cerrar

- **Responde al usuario** en lenguaje simple: "La factura se había guardado con un punto al final del número. La corregí y ya está autorizada; la clienta puede recibirla."
- **Completa el caso** con la causa, el script, la evidencia del paso 7 y una **prevención**. Por ejemplo, una consulta diaria que busque números que no sigan el formato `999-999-999999999`, o hablar con el usuario `jperez` sobre cómo ingresó el número.

Haz los pasos 1 a 3 con `soporte_ro` y pégame las salidas. Lo revisamos antes de pasar a la corrección.