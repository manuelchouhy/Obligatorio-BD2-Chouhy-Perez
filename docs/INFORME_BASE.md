# Base para el informe del obligatorio

Este archivo sirve como estructura editable. Debe combinarse con las tres versiones reales del MER y con la bitácora del equipo.

## 1. Introducción

El proyecto implementa un sistema cliente/servidor para comercializar, transferir y validar entradas de eventos deportivos de alta concurrencia. El desafío principal consiste en separar la compra de la tenencia actual, conservar la cadena de custodia, impedir sobreventa y doble ingreso, y aplicar permisos por rol y jurisdicción.

## 2. Información teórica utilizada

### 2.1 Modelo relacional e integridad

Se utilizan claves primarias, claves foráneas, claves candidatas compuestas, restricciones `CHECK`, índices únicos, triggers y procedimientos almacenados. Las reglas que afectan simultáneamente varios registros se ejecutan dentro de transacciones InnoDB.

### 2.2 Control de concurrencia

El aforo no puede resolverse únicamente contando entradas antes de insertar, porque dos ventas simultáneas podrían observar la misma disponibilidad. La solución bloquea la fila de `evento_sector` con `SELECT ... FOR UPDATE`; de esta forma, las compras del mismo sector se serializan durante el tramo crítico.

### 2.3 Control de acceso basado en roles

La identidad se representa en `usuario`, mientras que `usuario_rol` permite autorizar operaciones. Los perfiles especializados conservan sus atributos particulares. El servidor comprueba roles antes de llamar a SQL y la base vuelve a verificar las reglas de jurisdicción más sensibles.

### 2.4 Token dinámico

Cada solicitud invalida el token activo anterior y crea uno nuevo con vencimiento a 30 segundos. La base almacena SHA-256 del token, no el valor plano. La validación exige coincidencia, vigencia, entrada activa, venta paga, dispositivo activo y asignación del funcionario al evento-sector.

## 3. Alternativas estudiadas

### Alternativa A — Aplicación monolítica con toda la lógica en Java

La base conservaría tablas y claves foráneas, mientras Java calcularía aforo, comisión, transferencias y validación. Es fácil de programar inicialmente, pero los controles podrían ser omitidos por otro cliente o por una operación SQL directa. También aumenta el riesgo de condiciones de carrera si la aplicación no bloquea correctamente.

### Alternativa B — MySQL con lógica SQL y cliente de escritorio Java

Las operaciones críticas se implementarían en procedimientos almacenados y un cliente Java Swing consumiría la base. La integridad sería buena, pero la instalación en múltiples equipos y el mantenimiento de versiones del cliente serían menos cómodos.

### Alternativa C — MySQL con procedimientos + servidor Java + cliente web

MySQL conserva la integridad y las transacciones. Un servidor Java centraliza autenticación, autorización y API. El navegador actúa como cliente liviano. Esta alternativa separa responsabilidades, permite múltiples usuarios simultáneos y facilita una futura aplicación móvil que reutilice la misma API.

## 4. Alternativa elegida

Se eligió la alternativa C. Las reglas críticas permanecen en SQL para que no dependan de una pantalla particular, mientras el servidor Java aporta seguridad de sesión y una interfaz cliente/servidor clara. Docker Compose permite reproducir la instalación en Linux con un único comando.

## 5. Evolución del MER

### Versión 1

Describir el primer modelo, sus entidades iniciales y problemas detectados.

### Versión 2

Explicar la separación entre venta, entrada y propietario; la incorporación de `evento_sector`; y la cadena de transferencias.

### Versión 3 final

Explicar los cambios finales: horarios por intervalo, precio histórico, roles, asignación directa a evento-sector, tokens QR, validación y sesiones.

> Insertar aquí las tres imágenes o exportaciones del MER que el grupo ya produjo.

## 6. Implementación

### 6.1 Base de datos

El esquema se encuentra en `database/init/01_schema.sql`. Los triggers y procedimientos están en `02_logic.sql`; las vistas en `03_views.sql`; los datos en `04_seed.sql`.

### 6.2 Aplicación

El servidor está implementado en Java 21 usando el servidor HTTP del JDK y JDBC. La interfaz es una aplicación web estática. Los componentes y secuencias se documentan en `ARQUITECTURA.md`.

### 6.3 Decisiones destacadas

- Documento único por país, tipo y número.
- Evento con inicio y fin para detectar superposición real.
- Entrada con precio histórico.
- Venta de hasta cinco entradas dentro de una única transacción.
- Una transferencia pendiente por entrada y máximo tres aceptadas.
- Token de 30 segundos almacenado como hash.
- Entrada consumida irreversible.
- Funcionario vinculado a dispositivo y asignado a evento-sector.

## 7. Pruebas

Utilizar `CASOS_PRUEBA.md`, `database/tests/pruebas_manuales.sql` y `scripts/prueba_demo.ps1`. Agregar capturas de los casos exitosos y de los errores esperados.

## 8. Conclusiones

La solución demuestra que una base relacional puede sostener la consistencia del ciclo completo de una entrada: emisión, propiedad inicial, transferencias y consumo final. El uso combinado de restricciones, transacciones y procedimientos reduce la posibilidad de estados inválidos. Como pasos futuros pueden agregarse un proveedor real de pagos, representación QR gráfica, lectura mediante cámara, observabilidad y despliegue redundante.

## 9. Referencias

Completar con las fuentes efectivamente consultadas por el equipo y aplicar formato APA en cada párrafo correspondiente. No incluir fuentes que no hayan sido leídas.
