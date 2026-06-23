# Obligatorio BDII — Ticketing Mundial 2026

## Ejecutar en Windows

Requisitos: Docker Desktop abierto y conexión a Internet la primera vez que Docker descargue las imágenes.

1. Abrir CMD dentro de la carpeta `OBLIGATORIO_BD2_COMPLETO`.
2. Ejecutar:

```bat
docker compose up --build
```

3. Esperar a que aparezca:

```text
Ticketing Mundial disponible en http://localhost:8080
```

4. Abrir en el navegador: `http://localhost:8080`

También se puede hacer doble clic en `scripts\iniciar.bat`.

## Usuarios de demostración

| Perfil | Correo | Contraseña |
| Administrador sede USA | `admin@ucu.edu.uy` | `Admin123!` |
| Funcionario | `funcionario@ucu.edu.uy` | `Func123!` |
| Usuario comprador | `pedro@ucu.edu.uy` | `Pedro123!` |
| Usuario destinatario | `maria@ucu.edu.uy` | `Maria123!` |

El dispositivo del funcionario es `DEV-SCAN-001`.


## Reiniciar la base desde cero

Los scripts de `/database/init` solo se ejecutan cuando se crea el volumen de MySQL. Para borrar todos los datos y cargarlos nuevamente:

```bat
docker compose down -v
docker compose up --build
```

O ejecutar `scripts\reiniciar_base.bat`.

## Puertos

- Aplicación web/API: `8080`
- MySQL desde la computadora: `3307`
- Usuario MySQL: `ticketing_app`
- Contraseña demo: `ticketing_app_2026`
- Base: `ticketing`

## Estructura

```text
app/                 servidor Java e interfaz web
database/init/       esquema, triggers, procedimientos, vistas y datos
docs/                arquitectura, API, matriz de requisitos y pruebas
scripts/             comandos de inicio y prueba
original/            archivos SQL originales, conservados como referencia
```

## Consideraciones de seguridad

Las contraseñas se almacenan mediante PBKDF2-HMAC-SHA256 con salt individual. Las sesiones y los códigos QR se guardan como hashes SHA-256. Las credenciales incluidas son únicamente para la demo; antes de publicar el repositorio, deben moverlas a variables de entorno y usar claves nuevas.

