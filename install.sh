#!/usr/bin/env bash
set -Eeuo pipefail

# Antonio MX - Independent BHTTP installer
# Only redistribute/use the engine if you have permission from its owner.

RELEASE_URL="${BHTTP_BINARY_URL:-}"
EXPECTED_SHA256="${BHTTP_SHA256:-}"
INSTALL_BIN="/usr/local/bin/superflash-bhttp-server"
CONFIG_DIR="/etc/bhttp"
CONFIG_FILE="${CONFIG_DIR}/config"
SERVICE_FILE="/etc/systemd/system/bhttp.service"
MANAGER="/usr/local/bin/bhttp"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; NC='\033[0m'

need_root() {
  [[ $EUID -eq 0 ]] || { echo "Ejecuta como root: sudo $0"; exit 1; }
}
banner() {
  echo -e "${CYAN}"
  echo "╔══════════════════════════════════════════════╗"
  echo "║       ANTONIO MX - BHTTP INSTALLER          ║"
  echo "║          INSTALADOR INDEPENDIENTE           ║"
  echo "╚══════════════════════════════════════════════╝"
  echo -e "${NC}"
}
check_os_arch() {
  [[ -r /etc/os-release ]] || { echo "No se detecta Ubuntu/Debian."; exit 1; }
  . /etc/os-release
  case "${ID:-}" in ubuntu|debian) ;; *) echo "Sistema no compatible: ${ID:-desconocido}"; exit 1 ;; esac
  case "$(uname -m)" in x86_64|amd64) ;; *) echo "Este binario solo está preparado para x86_64/amd64."; exit 1 ;; esac
}
install_dependencies() {
  apt-get update -y
  apt-get install -y curl ca-certificates
}
download_binary() {
  if [[ -z "$RELEASE_URL" || -z "$EXPECTED_SHA256" ||
        "$RELEASE_URL" == "REPLACE_WITH_RELEASE_ASSET_URL" ||
        "$EXPECTED_SHA256" == "REPLACE_WITH_SHA256" ]]; then
    echo -e "${YELLOW}Configura BHTTP_BINARY_URL y BHTTP_SHA256 antes de instalar.${NC}"
    echo "Ejemplo:"
    echo "  BHTTP_BINARY_URL='https://github.com/USUARIO/REPO/releases/download/v1.0.0/superflash-bhttp-server' \\"
    echo "  BHTTP_SHA256='HASH_SHA256_DEL_BINARIO' sudo -E bash $0"
    exit 2
  fi

  local tmp
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' EXIT
  curl -fL --retry 3 --connect-timeout 15 "$RELEASE_URL" -o "$tmp"
  echo "${EXPECTED_SHA256}  ${tmp}" | sha256sum -c -
  install -m 0755 "$tmp" "$INSTALL_BIN"
  "$INSTALL_BIN" --self-test
  "$INSTALL_BIN" --version
}
write_config() {
  mkdir -p "$CONFIG_DIR"
  if [[ -f "$CONFIG_FILE" ]]; then
    echo "Configuración existente conservada: $CONFIG_FILE"
    return
  fi

  local port backend ttl sessions
  read -rp "Puerto BHTTP [80]: " port
  port="${port:-80}"
  read -rp "Puerto SSH destino [22]: " backend
  backend="${backend:-22}"
  read -rp "TTL de sesión [180]: " ttl
  ttl="${ttl:-180}"
  read -rp "Máximo de sesiones [1024]: " sessions
  sessions="${sessions:-1024}"

  for value in "$port" "$backend" "$ttl" "$sessions"; do
    [[ "$value" =~ ^[0-9]+$ ]] || { echo "Valor numérico inválido."; exit 1; }
  done
  (( port >= 1 && port <= 65535 )) || { echo "Puerto BHTTP inválido."; exit 1; }
  (( backend >= 1 && backend <= 65535 )) || { echo "Puerto SSH inválido."; exit 1; }
  (( ttl >= 1 && sessions >= 1 )) || { echo "TTL/sesiones deben ser mayores que cero."; exit 1; }

  cat > "$CONFIG_FILE" <<EOF
BHTTP_PORT=${port}
BACKEND_PORT=${backend}
SESSION_TTL=${ttl}
MAX_SESSIONS=${sessions}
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
}
write_manager() {
  cat > "$MANAGER" <<'EOF'
#!/usr/bin/env bash
set -e
SERVICE="bhttp.service"
CONFIG="/etc/bhttp/config"
menu() {
  clear 2>/dev/null || true
  echo "╔══════════════════════════════════════════════╗"
  echo "║          ANTONIO MX - BHTTP                 ║"
  echo "╠══════════════════════════════════════════════╣"
  echo "║  1) Instalar / reparar servicio             ║"
  echo "║  2) Iniciar servicio                        ║"
  echo "║  3) Detener servicio                        ║"
  echo "║  4) Reiniciar servicio                      ║"
  echo "║  5) Estado                                  ║"
  echo "║  6) Ver logs                                ║"
  echo "║  7) Configurar puertos                      ║"
  echo "║  8) Self-test del binario                   ║"
  echo "║  9) Desinstalar servicio                    ║"
  echo "║  0) Salir                                   ║"
  echo "╚══════════════════════════════════════════════╝"
}
install_service() {
  [[ -x /usr/local/bin/superflash-bhttp-server ]] || { echo "No está instalado el binario."; return; }
  [[ -f "$CONFIG" ]] || { echo "No existe $CONFIG"; return; }
  systemctl daemon-reload
  systemctl enable --now "$SERVICE"
  echo "Servicio instalado y habilitado."
}
while true; do
  menu
  read -rp "Selecciona: " opt
  case "$opt" in
    1) install_service ;;
    2) systemctl start "$SERVICE" ;;
    3) systemctl stop "$SERVICE" ;;
    4) systemctl restart "$SERVICE" ;;
    5) systemctl status "$SERVICE" --no-pager ;;
    6) journalctl -u "$SERVICE" -n 80 --no-pager ;;
    7)
       if [[ -f "$CONFIG" ]]; then
         cp -a "$CONFIG" "${CONFIG}.backup.$(date +%Y%m%d-%H%M%S)"
         EDITOR="${EDITOR:-nano}"
         command -v "$EDITOR" >/dev/null 2>&1 || EDITOR=vi
         "$EDITOR" "$CONFIG"
         systemctl restart "$SERVICE"
       else echo "No existe configuración."; fi ;;
    8) /usr/local/bin/superflash-bhttp-server --self-test ;;
    9)
       read -rp "¿Desinstalar servicio y configuración? (s/N): " confirm
       if [[ "$confirm" =~ ^[sS]$ ]]; then
         systemctl disable --now "$SERVICE" 2>/dev/null || true
         rm -f /etc/systemd/system/bhttp.service
         systemctl daemon-reload
         echo "Servicio eliminado. Binario/configuración se conservan."
       fi ;;
    0) exit 0 ;;
    *) echo "Opción inválida." ;;
  esac
  echo
  read -rp "Enter para continuar..." _
done
EOF
  chmod 0755 "$MANAGER"
}
main() {
  need_root
  check_os_arch
  banner
  install_dependencies
  download_binary
  write_config
  write_service
  write_manager
  systemctl daemon-reload
  systemctl enable --now bhttp.service
  echo
  echo -e "${GREEN}Instalación completada.${NC}"
  echo "Administración: bhttp"
  systemctl status bhttp.service --no-pager || true
}
main "$@"
