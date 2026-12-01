# Antonio MX - BHTTP Independent Installer

Instalador independiente para Ubuntu/Debian x86_64 con systemd.

> **Aviso de distribución:** el motor BHTTP no se incluye en este repositorio. Solo publiques o distribuyas el ejecutable si tienes autorización de su titular.

## Qué instala

- Ejecutable en `/usr/local/bin/superflash-bhttp-server`
- Configuración en `/etc/bhttp/config`
- Servicio systemd `bhttp.service`
- Administrador interactivo `/usr/local/bin/bhttp`

## Requisitos

- Ubuntu o Debian x86_64/amd64
- systemd y acceso root
- URL de un binario BHTTP autorizado, publicado como Release asset
- SHA256 exacto de ese binario

## Instalación

Clona el repositorio:

```bash
apt-get update && apt-get install -y git
git clone https://github.com/luis579/BHTTP-INDEPENDENT-INSTALLER.git
cd BHTTP-INDEPENDENT-INSTALLER
```

Ejecuta el instalador indicando la URL del asset y su checksum:

```bash
BHTTP_BINARY_URL='URL_DEL_ASSET_AUTORIZADO' \
BHTTP_SHA256='SHA256_DE_64_CARACTERES' \
sudo -E bash install.sh
```

El instalador valida el SHA256 y ejecuta `--self-test` antes de activar el servicio.

## Valores iniciales

- Puerto BHTTP: 80
- Backend SSH: 22
- TTL de sesión: 180 segundos
- Máximo de sesiones: 1024
- Timeout de petición: 30 segundos
- Read wait: 2 ms
- Sequence wait: 6
- Máximo de peticiones por conexión: 2048

Comprueba que el puerto elegido esté libre antes de instalar. Si Nginx, Apache u otro servicio ya ocupa el puerto 80, selecciona otro puerto.

## Administrar

```bash
sudo bhttp
```

El menú permite iniciar, detener, reiniciar, consultar estado y logs, editar puertos, ejecutar self-test y retirar el servicio. La desinstalación conserva el ejecutable y la configuración.

## Huella del binario de referencia

El ejecutable de referencia compartido durante la preparación tenía esta huella SHA256:

```
6c539261249d79dd49f3ef0564bfd08f4c9bfcef7086eea36d645e027200e039
```

Verifica que el archivo publicado sea exactamente el autorizado antes de usar esa huella. El instalador no descarga automáticamente desde una URL fija ni contiene el ejecutable.
