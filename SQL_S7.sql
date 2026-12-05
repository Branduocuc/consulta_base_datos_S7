-- CASO 1: BONIFICACION DE TRABAJADORES

-- Sinonimos de las tablas que vamos a usar.
CREATE OR REPLACE SYNONYM SIN_TRABAJADOR FOR TRABAJADOR;
CREATE OR REPLACE SYNONYM SIN_BONO_ANTIGUEDAD FOR BONO_ANTIGUEDAD;
CREATE OR REPLACE SYNONYM SIN_TICKETS FOR TICKETS_CONCIERTO;

-- Secuencia para numerar los registros.
CREATE SEQUENCE SEQ_DET_BONIF
START WITH 100
INCREMENT BY 10
NOCACHE
NOCYCLE;

-- Calculamos las bonificaciones y las guardamos en la tabla.
INSERT INTO DETALLE_BONIFICACIONES_TRABAJADOR
    (NUM, RUT, NOMBRE_TRABAJADOR, SUELDO_BASE,
     NUM_TICKET, DIRECCION, SISTEMA_SALUD, MONTO,
     BONIF_X_TICKET, SIMULACION_X_TICKET, SIMULACION_ANTIGUEDAD)
SELECT
    SEQ_DET_BONIF.NEXTVAL AS num,
    TO_CHAR(t.numrut) || '-' || UPPER(t.dvrut) AS rut,
    INITCAP(TRIM(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno))
        AS nombre_trabajador,
    t.sueldo_base AS sueldo_base,
    NVL(TO_CHAR(tc.nro_ticket), 'No hay info') AS num_ticket,
    t.direccion AS direccion,
    i.nombre_isapre AS sistema_salud,
    NVL(tc.monto_ticket, 0) AS monto,
    ROUND(CASE
        WHEN tc.monto_ticket > 100000 THEN tc.monto_ticket * 0.07
        WHEN tc.monto_ticket > 50000 THEN tc.monto_ticket * 0.05
        ELSE 0
    END) AS bonif_x_ticket,
    ROUND(t.sueldo_base + CASE
        WHEN tc.monto_ticket > 100000 THEN tc.monto_ticket * 0.07
        WHEN tc.monto_ticket > 50000 THEN tc.monto_ticket * 0.05
        ELSE 0
    END) AS simulacion_x_ticket,
    ROUND(t.sueldo_base * (1 + NVL(ba.porcentaje, 0)))
        AS simulacion_antiguedad
FROM SIN_TRABAJADOR t
INNER JOIN ISAPRE i
    ON t.cod_isapre = i.cod_isapre
LEFT JOIN SIN_TICKETS tc
    ON t.numrut = tc.numrut_t
LEFT JOIN SIN_BONO_ANTIGUEDAD ba
    ON TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecing) / 12)
       BETWEEN ba.limite_inferior AND ba.limite_superior
WHERE i.porc_desct_isapre > 4
  AND TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecnac) / 12) < 50;

COMMIT;

-- Mostramos el resultado ordenado por monto y nombre.
SELECT
    num,
    rut,
    nombre_trabajador,
    '$' || TO_CHAR(sueldo_base, 'FM999G999G999',
         'NLS_NUMERIC_CHARACTERS='',.''') AS sueldo_base,
    num_ticket,
    direccion,
    sistema_salud,
    '$' || TO_CHAR(monto, 'FM999G999G999',
         'NLS_NUMERIC_CHARACTERS='',.''') AS monto,
    '$' || TO_CHAR(bonif_x_ticket, 'FM999G999G999',
         'NLS_NUMERIC_CHARACTERS='',.''') AS bonif_x_ticket,
    '$' || TO_CHAR(simulacion_x_ticket, 'FM999G999G999',
         'NLS_NUMERIC_CHARACTERS='',.''') AS simulacion_x_ticket,
    '$' || TO_CHAR(simulacion_antiguedad, 'FM999G999G999',
         'NLS_NUMERIC_CHARACTERS='',.''') AS simulacion_antiguedad
FROM DETALLE_BONIFICACIONES_TRABAJADOR
ORDER BY monto DESC, nombre_trabajador ASC;


-- CASO 2: VISTAS E INDICES

-- Etapa 1: vista de aumentos por estudios.

-- Sinonimos para usar las tablas del caso.
CREATE OR REPLACE SYNONYM SIN_BONO_ESCOLAR FOR BONO_ESCOLAR;
CREATE OR REPLACE SYNONYM SIN_TIPO_TRABAJADOR FOR TIPO_TRABAJADOR;

-- Vista con los sueldos y el aumento por estudios.
CREATE OR REPLACE VIEW V_AUMENTOS_ESTUDIOS AS
SELECT
    TO_CHAR(t.numrut, 'FM99G999G999',
        'NLS_NUMERIC_CHARACTERS='',.''') AS rut_trabajador,
    INITCAP(TRIM(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno))
        AS trabajador,
    be.descrip AS descrip,
    TO_CHAR(be.porc_bono, 'FM0000000') AS pct_estudios,
    t.sueldo_base AS sueldo_actual,
    ROUND(t.sueldo_base * be.porc_bono / 100) AS aumento,
    '$' || TO_CHAR(ROUND(t.sueldo_base * (1 + be.porc_bono / 100)),
        'FM999G999G999', 'NLS_NUMERIC_CHARACTERS='',.''')
        AS sueldo_aumentado
FROM SIN_TRABAJADOR t
INNER JOIN SIN_BONO_ESCOLAR be
    ON t.id_escolaridad_t = be.id_escolar
INNER JOIN SIN_TIPO_TRABAJADOR tt
    ON t.id_categoria_t = tt.id_categoria
WHERE tt.desc_categoria = 'CAJERO'
   OR t.numrut IN (
        SELECT af.numrut_t
        FROM ASIGNACION_FAMILIAR af
        GROUP BY af.numrut_t
        HAVING COUNT(*) BETWEEN 1 AND 2
   )
WITH READ ONLY;

-- Consultamos la vista en el orden solicitado.
SELECT *
FROM V_AUMENTOS_ESTUDIOS
ORDER BY pct_estudios ASC, trabajador ASC;


-- Etapa 2: indices para la busqueda por apellido materno.

-- Indice para buscar el apellido directamente.
CREATE INDEX IDX_TRABAJADOR_APMAT
ON TRABAJADOR(apmaterno);

-- Indice para buscar el apellido usando UPPER.
CREATE INDEX IDX_TRABAJADOR_APMAT_UP
ON TRABAJADOR(UPPER(apmaterno));

-- Revisamos el plan de la primera consulta.
EXPLAIN PLAN FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM TRABAJADOR t
INNER JOIN ISAPRE i
    ON t.cod_isapre = i.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY 3;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- Revisamos el plan de la consulta con UPPER.
EXPLAIN PLAN FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM TRABAJADOR t
INNER JOIN ISAPRE i
    ON t.cod_isapre = i.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY 3;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);
