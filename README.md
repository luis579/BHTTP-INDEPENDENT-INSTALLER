# Antonio MX - BHTTP Independent Installer

Instalador independiente para VPS Ubuntu/Debian x86_64. Descarga desde el Release oficial los dos binarios originales, verifica sus SHA-256 y configura el servicio systemd.

## Instalación rápida en una VPS nueva

Ejecuta como root:

```bash
apt-get update && apt-get install -y curl
curl -fsSL -o install-bhttp.sh https://raw.githubusercontent.com/luis579/BHTTP-INDEPENDENT-INSTALLER/main/install.sh
bash install-bhttp.sh
```

El instalador descarga automáticamente los assets de la versión `v1.0.0`:

- `superflash-bhttp-server`
- `superflash-bhttp-manager`

Verifica las huellas SHA-256 antes de instalar los binarios. También ejecuta el self-test del motor antes de activar el servicio.

## Requisitos y configuración

- Ubuntu o Debian x86_64/amd64 con systemd.
- Acceso root.
- Conexión a Internet para descargar los binarios.
- Puerto TCP de escucha libre.
- Servicio SSH disponible en el puerto backend configurado.

Durante la instalación se solicitan:
- Puerto BHTTP (por defecto 80).
- Puerto backend SSH (por defecto 22).
- TTL de sesión (por defecto 180 segundos).
- Máximo de sesiones (por defecto 1024).

Si el puerto de escucha está ocupado, el instalador se detiene sin cerrar ni modificar el proceso que lo utiliza. Si UFW está activo, intenta permitir únicamente el puerto TCP BHTTP seleccionado.

## Archivos instalados

- Motor: `/usr/local/bin/superflash-bhttp-server`
- Administrador original: `/usr/local/bin/superflash-bhttp-manager`
- Menú de administración: `/usr/local/bin/bhttp`
- Configuración: `/etc/bhttp/config`
- Servicio systemd: `bhttp.service`

## Administración

```bash
bhttp
systemctl status bhttp --no-pager
journalctl -u bhttp -f
```

El menú permite iniciar, detener, reiniciar y consultar el servicio, ver logs, ejecutar el self-test y abrir el administrador original.

## Huellas SHA-256 publicadas

```
superflash-bhttp-server
6c539261249d79dd49f3ef0564bfd08f4c9bfcef7086eea36d645e027200e039

superflash-bhttp-manager
65b7bbbedd9c0e52e2fdbd0c9f1d43f7bbad78dc2351ccdace140e46305a481a
```

Los binarios se descargan del Release publicado: https://github.com/luis579/BHTTP-INDEPENDENT-INSTALLER/releases/tag/v1.0.0
