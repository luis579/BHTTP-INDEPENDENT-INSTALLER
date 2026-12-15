# Antonio MX - BHTTP Independent Installer

Instalador independiente para Ubuntu/Debian x86_64. Descarga los dos ejecutables publicados en el Release v1.0.0 y verifica sus SHA-256 antes de instalarlos.

## Instalación o reinstalación

Ejecutar como root:

```bash
curl -fsSL -o install-bhttp.sh https://raw.githubusercontent.com/luis579/BHTTP-INDEPENDENT-INSTALLER/main/install.sh
bash install-bhttp.sh
```

También puedes repetir exactamente esos dos comandos para reinstalar/actualizar el instalador y los binarios. Si `/etc/bhttp/config` ya existe, se conserva y no vuelve a preguntar los valores iniciales.

Después de instalar:

```bash
bhttp
```

## Menú de administración

1. Desinstalar BHTTP independiente (pide escribir `ELIMINAR`).
2. Iniciar / reiniciar servicio.
3. Detener servicio.
4. Cambiar puerto BHTTP principal.
5. Cambiar puerto SSH backend.
6. Agregar puerto BHTTP adicional (crea una unidad systemd independiente).
7. Eliminar puerto BHTTP adicional.
8. Ajustar máximo de sesiones.
9. Reaplicar optimización del servicio BHTTP.
10. Autoprueba del motor, estado de systemd y puerto principal.

El menú utiliza colores y muestra el estado del servicio.

**Aislamiento:** el instalador solo administra `bhttp.service`, `bhttp-extra-*.service`, `/etc/bhttp` y sus propios ejecutables. No reemplaza ni detiene `superflash-bhttp.service`, SSH, `btun.service`, `btun-secondary.service`, Nginx ni el bot. La opción 9 aplica límites de recursos únicamente a la unidad BHTTP; deliberadamente no cambia parámetros globales de red (`sysctl`) que podrían afectar a otros servicios.


## Administración segura de puertos adicionales

Cada puerto adicional se ejecuta en su propia unidad `bhttp-extra-PORT.service`. Al agregarlo, el menú valida el rango TCP, evita colisiones con listeners existentes, crea la configuración y la unidad, habilita el inicio automático y comprueba que systemd esté activo y que exista un listener TCP real. Si la comprobación falla, elimina únicamente la instancia que acaba de crear.

Si UFW está instalado y activo, el gestor agrega una regla TCP para el puerto cuando no existe una regla previa y registra únicamente las reglas que él mismo creó. Al eliminar una instancia o desinstalar este BHTTP, retira únicamente las reglas registradas y que todavía muestran la marca `ANTONIO-MX-BHTTP`; la eliminación también especifica esa marca. Si la regla ya no conserva la marca, no borra ninguna regla y limpia el registro obsoleto. Las reglas preexistentes o modificadas por otro administrador no se eliminan. Si UFW no está activo, no cambia el firewall del sistema y lo informa en pantalla.

El panel diferencia el estado de systemd, el listener local y la regla UFW. Un listener activo no garantiza acceso desde Internet: el firewall de la nube/proveedor, el router o las políticas de red externas pueden requerir habilitar el mismo puerto TCP por separado. El gestor no cambia reglas de otros firewalls ni desactiva protecciones globales.

## Rutas propias

- Motor: `/usr/local/bin/superflash-bhttp-server`
- Administrador original: `/usr/local/bin/superflash-bhttp-manager`
- Menú: `/usr/local/bin/bhttp`
- Configuración principal: `/etc/bhttp/config`
- Unidades adicionales: `/etc/systemd/system/bhttp-extra-PORT.service`
- Servicio principal: `/etc/systemd/system/bhttp.service`

## Binarios y verificación

Release: https://github.com/luis579/BHTTP-INDEPENDENT-INSTALLER/releases/tag/v1.0.0

```
superflash-bhttp-server
6c539261249d79dd49f3ef0564bfd08f4c9bfcef7086eea36d645e027200e039

superflash-bhttp-manager
65b7bbbedd9c0e52e2fdbd0c9f1d43f7bbad78dc2351ccdace140e46305a481a
```

Requisitos: Ubuntu/Debian x86_64, systemd, acceso root y conexión a Internet. El puerto principal debe estar libre al instalar por primera vez.


## Validación automática

Cada Pull Request ejecuta `bash -n` sobre `install.sh` y sobre el menú BHTTP generado desde el heredoc, además de `git diff --check`. Estas comprobaciones validan sintaxis y formato; antes de producción también se recomienda probar agregar, consultar y eliminar puertos en una VPS de prueba con UFW activo e inactivo.
