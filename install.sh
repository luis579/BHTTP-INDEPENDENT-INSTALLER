#!/usr/bin/env bash
set -Eeuo pipefail

# Antonio MX - BHTTP independent installer
# Ubuntu/Debian x86_64. Downloads the two original release assets and verifies SHA-256.

readonly RELEASE_BASE="https://github.com/luis579/BHTTP-INDEPENDENT-INSTALLER/releases/download/v1.0.0"
readonly SERVER_URL="${RELEASE_BASE}/superflash-bhttp-server"
readonly MANAGER_URL="${RELEASE_BASE}/superflash-bhttp-manager"
readonly SERVER_SHA256="6c539261249d79dd49f3ef0564bfd08f4c9bfcef7086eea36d645e027200e039"
readonly MANAGER_SHA256="65b7bbbedd9c0e52e2fdbd0c9f1d43f7bbad78dc2351ccdace140e46305a481a"

readonly BIN_DIR="/usr/local/bin"
readonly SERVER_BIN="${BIN_DIR}/superflash-bhttp-server"
readonly MANAGER_BIN="${BIN_DIR}/superflash-bhttp-manager"
readonly CONFIG_DIR="/etc/bhttp"
readonly CONFIG_FILE="${CONFIG_DIR}/config"
readonly SERVICE_FILE="/etc/systemd/system/bhttp.service"
readonly MENU_BIN="${BIN_DIR}/bhttp"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log() { echo -e "${CYAN}[BHTTP]${NC} $*"; }
ok() { echo -e "${GREEN}[OK]${NC} $*"; }
warn() { echo -e "${YELLOW}[AVISO]${NC} $*"; }
die() { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

need_root() {
  [[ "${EUID}" -eq 0 ]] || die "Ejecuta como root: sudo bash install.sh"
}

check_platform() {
  [[ -r /etc/os-release ]] || die "No se pudo identificar el sistema operativo."
  . /etc/os-release
  case "${ID:-}" in
    ubuntu|debian) ;;
    *) die "Sistema no compatible: ${PRETTY_NAME:-${ID:-desconocido}}. Se requiere Ubuntu/Debian." ;;
  esac
  case "$(uname -m)" in
    x86_64|amd64) ;;
    *) die "Arquitectura no compatible: $(uname -m). Los binarios publicados son x86_64." ;;
  esac
  command -v systemctl >/dev/null 2>&1 || die "Se requiere systemd."
}

install_dependencies() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y ca-certificates curl coreutils iproute2
}

download_verified() {
  local url="$1" expected="$2" destination="$3" temp
  temp="$(mktemp)"
  if ! curl -fL --retry 3 --retry-delay 2 --connect-timeout 20 "$url" -o "$temp"; then
    rm -f "$temp"
    die "No se pudo descargar: $url"
  fi
  echo "${expected}  ${temp}" | sha256sum -c - >/dev/null || {
    rm -f "$temp"
    die "SHA-256 incorrecto para ${destination}. No se instaló el archivo."
  }
  install -m 0755 "$temp" "$destination"
  rm -f "$temp"
  ok "Descargado y verificado: ${destination}"
}

valid_port() {
  [[ "$1" =~ ^[0-9]+$ ]] && (( $1 >= 1 && $1 <= 65535 ))
}

port_in_use() {
  ss -H -ltn "sport = :$1" 2>/dev/null | grep -q .
}

configure_values() {
  local bhttp_port backend_port ttl max_sessions
  if [[ -f "$CONFIG_FILE" ]]; then
    warn "Se conserva la configuración existente: $CONFIG_FILE"
    return
  fi

  echo
  read -rp "Puerto de escucha BHTTP [80]: " bhttp_port
  bhttp_port="${bhttp_port:-80}"
  read -rp "Puerto SSH de destino [22]: " backend_port
  backend_port="${backend_port:-22}"
  read -rp "TTL de sesión en segundos [180]: " ttl
  ttl="${ttl:-180}"
  read -rp "Máximo de sesiones [1024]: " max_sessions
  max_sessions="${max_sessions:-1024}"

  valid_port "$bhttp_port" || die "Puerto BHTTP inválido."
  valid_port "$backend_port" || die "Puerto SSH inválido."
  [[ "$ttl" =~ ^[0-9]+$ ]] && (( ttl > 0 )) || die "TTL inválido."
  [[ "$max_sessions" =~ ^[0-9]+$ ]] && (( max_sessions > 0 )) || die "Máximo de sesiones inválido."

  if port_in_use "$bhttp_port"; then
    warn "El puerto $bhttp_port ya está ocupado."
    ss -ltnp "sport = :$bhttp_port" || true
    die "Elige un puerto libre y vuelve a ejecutar el instalador. No se detendrá ningún servicio existente."
  fi

  install -d -m 0755 "$CONFIG_DIR"
  cat > "$CONFIG_FILE" <<EOF
BHTTP_PORT=$bhttp_port
BACKEND_PORT=$backend_port
SESSION_TTL=$ttl
MAX_SESSIONS=$max_sessions
EOF
  chmod 0600 "$CONFIG_FILE"
}

write_service() {
  cat > "$SERVICE_FILE" <<'EOF'
[Unit]
Description=Antonio MX Independent BHTTP Service
After=network-online.target ssh.service sshd.service
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=/etc/bhttp/config
ExecStart=/usr/local/bin/superflash-bhttp-server --listen 0.0.0.0 --port ${BHTTP_PORT} --backend-host 127.0.0.1 --backend-port ${BACKEND_PORT} --session-ttl ${SESSION_TTL} --max-sessions ${MAX_SESSIONS} --request-timeout 30 --read-wait-ms 2 --sequence-wait 6 --max-requests-per-conn 2048
Restart=always
RestartSec=2
TimeoutStopSec=15
KillSignal=SIGTERM
LimitNOFILE=524288
LimitNPROC=131072
TasksMax=infinity
OOMScoreAdjust=-300

[Install]
WantedBy=multi-user.target
EOF
  chmod 0644 "$SERVICE_FILE"
}

write_menu() {
  cat > "$MENU_BIN" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
SERVICE="bhttp.service"
SERVER="/usr/local/bin/superflash-bhttp-server"
MANAGER="/usr/local/bin/superflash-bhttp-manager"

while true; do
  clear 2>/dev/null || true
  echo "╔════════════════════════════════════════════════════╗"
  echo "║             ANTONIO MX - BHTTP                     ║"
  echo "╠════════════════════════════════════════════════════╣"
  echo "║  1) Iniciar servicio                               ║"
  echo "║  2) Detener servicio                               ║"
  echo "║  3) Reiniciar servicio                             ║"
  echo "║  4) Estado del servicio                            ║"
  echo "║  5) Ver logs                                       ║"
  echo "║  6) Self-test del motor                            ║"
  echo "║  7) Abrir administrador original                  ║"
  echo "║  8) Ver configuración                              ║"
  echo "║  0) Salir                                          ║"
  echo "╚════════════════════════════════════════════════════╝"
  read -rp "Selecciona una opción: " option
  case "$option" in
    1) systemctl start "$SERVICE" ;;
    2) systemctl stop "$SERVICE" ;;
    3) systemctl restart "$SERVICE" ;;
    4) systemctl status "$SERVICE" --no-pager || true ;;
    5) journalctl -u "$SERVICE" -n 100 --no-pager ;;
    6) "$SERVER" --self-test ;;
    7)
       if [[ -x "$MANAGER" ]]; then
         "$MANAGER"
       else
         echo "No se encontró el administrador original."
       fi
       ;;
    8) cat /etc/bhttp/config ;;
    0) exit 0 ;;
    *) echo "Opción inválida." ;;
  esac
  echo
  read -rp "Presiona Enter para continuar..." _
done
EOF
  chmod 0755 "$MENU_BIN"
}

main() {
  need_root
  check_platform
  echo -e "${CYAN}"
  echo "╔════════════════════════════════════════════════════╗"
  echo "║       ANTONIO MX - INSTALADOR BHTTP 1.0.0         ║"
  echo "║          MOTOR + ADMINISTRADOR ORIGINAL            ║"
  echo "╚════════════════════════════════════════════════════╝"
  echo -e "${NC}"

  if systemctl is-active --quiet bhttp.service; then
    die "Ya existe un servicio bhttp.service activo. No se modificó."
  fi

  install_dependencies
  install -d -m 0755 "$BIN_DIR" "$CONFIG_DIR"
  download_verified "$SERVER_URL" "$SERVER_SHA256" "$SERVER_BIN"
  download_verified "$MANAGER_URL" "$MANAGER_SHA256" "$MANAGER_BIN"

  "$SERVER_BIN" --self-test
  "$SERVER_BIN" --version
  configure_values
  write_service
  write_menu

  systemctl daemon-reload
  systemctl enable --now bhttp.service

  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    # Add only the selected BHTTP TCP port; do not alter other firewall rules.
    . "$CONFIG_FILE"
    ufw allow "${BHTTP_PORT}/tcp" || warn "No se pudo añadir la regla UFW automáticamente."
  fi

  echo
  ok "Instalación terminada."
  echo "Comando de administración: bhttp"
  echo "Servicio: bhttp.service"
  echo "Configuración: $CONFIG_FILE"
  systemctl --no-pager --full status bhttp.service || true
}

main "$@"
