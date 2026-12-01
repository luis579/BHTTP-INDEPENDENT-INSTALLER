#!/usr/bin/env bash
set -Eeuo pipefail
R=https://github.com/luis579/BHTTP-INDEPENDENT-INSTALLER/releases/download/v1.0.0
S_SHA=6c539261249d79dd49f3ef0564bfd08f4c9bfcef7086eea36d645e027200e039
M_SHA=65b7bbbedd9c0e52e2fdbd0c9f1d43f7bbad78dc2351ccdace140e46305a481a
B=/usr/local/bin; C=/etc/bhttp; F=$C/config; U=/etc/systemd/system/bhttp.service
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; MAGENTA='\033[0;35m'; NC='\033[0m'
die(){ echo -e "$RED[ERROR]$NC $*" >&2; exit 1; }
valid(){ [[ "$1" =~ ^[0-9]+$ ]] && (( 10#$1 > 0 && 10#$1 < 65536 )); }
busy(){ ss -H -ltn "sport = :$1" 2>/dev/null | grep -q .; }
[[ "$EUID" -eq 0 ]] || die "Ejecuta como root."
. /etc/os-release
[[ "$ID" == ubuntu || "$ID" == debian ]] || die "Solo Ubuntu/Debian."
[[ "$(uname -m)" == x86_64 || "$(uname -m)" == amd64 ]] || die "Solo x86_64."
command -v systemctl >/dev/null || die "Se requiere systemd."
echo -e "$CYAN╔══════════════════════════════════════════════════════╗\n║      ANTONIO MX - BHTTP INSTALADOR / ACTUALIZADOR    ║\n╚══════════════════════════════════════════════════════╝$NC"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y curl ca-certificates coreutils iproute2
install -d -m 0755 "$B" "$C"
if [[ ! -s "$F" ]]; then
 read -rp "Puerto BHTTP principal [80]: " P; [[ -n "$P" ]] || P=80
 read -rp "Puerto SSH backend [22]: " Q; [[ -n "$Q" ]] || Q=22
 read -rp "TTL sesión [180]: " T; [[ -n "$T" ]] || T=180
 read -rp "Máximo sesiones [1024]: " X; [[ -n "$X" ]] || X=1024
 valid "$P" && valid "$Q" || die "Puerto inválido."
 [[ "$T" =~ ^[0-9]+$ ]] && (( T > 0 )) || die "TTL inválido."
 [[ "$X" =~ ^[0-9]+$ ]] && (( X > 0 )) || die "Sesiones inválidas."
 busy "$P" && die "Puerto principal ocupado; no se modificó el proceso que lo usa."
 printf 'BHTTP_PORT=%s\nBACKEND_PORT=%s\nSESSION_TTL=%s\nMAX_SESSIONS=%s\n' "$P" "$Q" "$T" "$X" > "$F"
 chmod 0600 "$F"
else
 echo -e "$YELLOW[INFO]$NC Se conservará $F"
fi
fetch(){ local url="$1" sha="$2" dst="$3" tmp; tmp="$(mktemp)"; curl -fL --retry 3 --connect-timeout 20 "$url" -o "$tmp" || { rm -f "$tmp"; die "Descarga fallida"; }; echo "$sha  $tmp" | sha256sum -c - >/dev/null || { rm -f "$tmp"; die "SHA-256 incorrecto"; }; install -m 0755 "$tmp" "$dst"; rm -f "$tmp"; }
systemctl stop bhttp.service 2>/dev/null || true
for f in /etc/systemd/system/bhttp-extra-*.service; do [[ -e "$f" ]] && systemctl stop "$(basename "$f")" 2>/dev/null || true; done
fetch "$R/superflash-bhttp-server" "$S_SHA" "$B/superflash-bhttp-server"
fetch "$R/superflash-bhttp-manager" "$M_SHA" "$B/superflash-bhttp-manager"
"$B/superflash-bhttp-server" --self-test
"$B/superflash-bhttp-server" --version
cat > "$U" <<'UNIT'
[Unit]
Description=Antonio MX BHTTP independiente
After=network-online.target
Wants=network-online.target
[Service]
Type=simple
EnvironmentFile=/etc/bhttp/config
ExecStart=/usr/local/bin/superflash-bhttp-server --listen 0.0.0.0 --port $BHTTP_PORT --backend-host 127.0.0.1 --backend-port $BACKEND_PORT --session-ttl $SESSION_TTL --max-sessions $MAX_SESSIONS --request-timeout 30 --read-wait-ms 2 --sequence-wait 6 --max-requests-per-conn 2048
Restart=always
RestartSec=2
TimeoutStopSec=15
KillSignal=SIGTERM
LimitNOFILE=262144
TasksMax=8192
[Install]
WantedBy=multi-user.target
UNIT
cat > "$B/bhttp" <<'MENU'
#!/usr/bin/env bash
set -Eeuo pipefail
R='\033[0;31m'; G='\033[0;32m'; Y='\033[1;33m'; C='\033[0;36m'; M='\033[0;35m'; N='\033[0m'
F=/etc/bhttp/config; D=/etc/systemd/system
load(){ [[ -r "$F" ]] || return 1; . "$F"; }
valid(){ [[ "$1" =~ ^[0-9]+$ ]] && (( 10#$1 > 0 && 10#$1 < 65536 )); }
busy(){ ss -H -ltn "sport = :$1" 2>/dev/null | grep -q .; }
save(){ local t; t="$(mktemp /etc/bhttp/config.XXXX)"; printf 'BHTTP_PORT=%s\nBACKEND_PORT=%s\nSESSION_TTL=%s\nMAX_SESSIONS=%s\n' "$BHTTP_PORT" "$BACKEND_PORT" "$SESSION_TTL" "$MAX_SESSIONS" > "$t"; chmod 0600 "$t"; mv "$t" "$F"; }
pause(){ echo; read -rp "Enter para continuar..." _ || true; }
change(){ load || return; local k="$1" v; read -rp "Nuevo valor: " v; case "$k" in main) valid "$v" || { echo "Puerto inválido"; return; }; [[ "$v" == "$BHTTP_PORT" ]] && return; busy "$v" && { echo "Puerto ocupado"; return; }; BHTTP_PORT="$v";; backend) valid "$v" || { echo "Puerto inválido"; return; }; BACKEND_PORT="$v";; sessions) [[ "$v" =~ ^[0-9]+$ ]] && (( v > 0 )) || { echo "Valor inválido"; return; }; MAX_SESSIONS="$v";; esac; save; systemctl restart bhttp.service; echo "Aplicado."; }
add(){ load || return; local p; read -rp "Puerto adicional: " p; valid "$p" || { echo "Puerto inválido"; return; }; [[ "$p" != "$BHTTP_PORT" && ! -e "/etc/bhttp/extra-$p.conf" ]] || { echo "Ya existe"; return; }; busy "$p" && { echo "Puerto ocupado"; return; }; printf 'EXTRA_PORT=%s\nEXTRA_BACKEND=%s\nSESSION_TTL=%s\nMAX_SESSIONS=%s\n' "$p" "$BACKEND_PORT" "$SESSION_TTL" "$MAX_SESSIONS" > "/etc/bhttp/extra-$p.conf"; chmod 0600 "/etc/bhttp/extra-$p.conf"; cat > "$D/bhttp-extra-$p.service" <<EXTRA
[Unit]
Description=Antonio MX BHTTP adicional $p
After=network-online.target
[Service]
Type=simple
EnvironmentFile=/etc/bhttp/extra-$p.conf
ExecStart=/usr/local/bin/superflash-bhttp-server --listen 0.0.0.0 --port \$EXTRA_PORT --backend-host 127.0.0.1 --backend-port \$EXTRA_BACKEND --session-ttl \$SESSION_TTL --max-sessions \$MAX_SESSIONS --request-timeout 30 --read-wait-ms 2 --sequence-wait 6 --max-requests-per-conn 2048
Restart=always
RestartSec=2
LimitNOFILE=262144
[Install]
WantedBy=multi-user.target
EXTRA
systemctl daemon-reload; systemctl enable --now "bhttp-extra-$p.service"; echo "Puerto adicional activado."; }
remove(){ local p; read -rp "Puerto adicional a eliminar: " p; [[ "$p" =~ ^[0-9]+$ && -e "$D/bhttp-extra-$p.service" ]] || { echo "No existe"; return; }; systemctl disable --now "bhttp-extra-$p.service" 2>/dev/null || true; rm -f "$D/bhttp-extra-$p.service" "/etc/bhttp/extra-$p.conf"; systemctl daemon-reload; echo "Eliminado."; }
uninstall(){ echo -e "$Y Se eliminará exclusivamente BHTTP independiente.$N"; read -rp "Escribe ELIMINAR: " a; [[ "$a" == ELIMINAR ]] || return; systemctl disable --now bhttp.service 2>/dev/null || true; local f; for f in "$D"/bhttp-extra-*.service; do [[ -e "$f" ]] || continue; systemctl disable --now "$(basename "$f")" 2>/dev/null || true; rm -f "$f"; done; rm -f "$D/bhttp.service"; rm -rf "$D/bhttp.service.d" /etc/bhttp; rm -f /usr/local/bin/superflash-bhttp-server /usr/local/bin/superflash-bhttp-manager /usr/local/bin/bhttp; systemctl daemon-reload; echo "BHTTP propio eliminado. Otros servicios intactos."; exit 0; }
optimize(){ mkdir -p "$D/bhttp.service.d"; printf '[Service]\nLimitNOFILE=262144\nTasksMax=8192\nRestartSec=2\n' > "$D/bhttp.service.d/10-performance.conf"; systemctl daemon-reload; systemctl restart bhttp.service; echo "Optimización aplicada solo a bhttp.service; sin cambios globales de red."; }
while true; do
 clear 2>/dev/null || true
 echo -e "$C╔══════════════════════════════════════════════════════════╗$N"
 echo -e "$C║$N       $M✦ ANTONIO MX | GESTOR BHTTP INDEPENDIENTE ✦$N       $C║$N"
 st="$(systemctl is-active bhttp.service 2>/dev/null || true)"
 [[ "$st" == active ]] && echo -e "$C║$N Estado: $G● ACTIVO$N" || echo -e "$C║$N Estado: $R● INACTIVO$N"
 echo -e "$C╠══════════════════════════════════════════════════════════╣$N"
 echo -e " ${Y}1)$N Desinstalar BHTTP independiente"
 echo -e " ${Y}2)$N Iniciar / Reiniciar servicio"
 echo -e " ${Y}3)$N Detener servicio"
 echo -e " ${Y}4)$N Cambiar puerto BHTTP principal"
 echo -e " ${Y}5)$N Cambiar puerto SSH backend"
 echo -e " ${Y}6)$N Agregar puerto BHTTP adicional"
 echo -e " ${Y}7)$N Eliminar puerto BHTTP adicional"
 echo -e " ${Y}8)$N Ajustar máximo de sesiones"
 echo -e " ${Y}9)$N Reaplicar optimización del servicio"
 echo -e " ${Y}10)$N Autoprueba completa"
 echo -e " ${Y}0)$N Salir"
 echo -e "$C╚══════════════════════════════════════════════════════════╝$N"
 read -rp "Opción: " op || exit 0
 case "$op" in
 1) uninstall;;
 2) if systemctl is-active --quiet bhttp.service; then systemctl restart bhttp.service; else systemctl start bhttp.service; fi; systemctl --no-pager status bhttp.service || true;;
 3) systemctl stop bhttp.service; echo "Detenido.";;
 4) change main;;
 5) change backend;;
 6) add;;
 7) remove;;
 8) change sessions;;
 9) optimize;;
 10) echo "Self-test:"; /usr/local/bin/superflash-bhttp-server --self-test; echo "Servicio:"; systemctl is-active bhttp.service; load && ss -ltnp "sport = :$BHTTP_PORT";;
 0) exit 0;;
 *) echo "Opción inválida";;
 esac
 pause
done
MENU
chmod 0755 "$B/bhttp"
systemctl daemon-reload
systemctl enable --now bhttp.service
for f in /etc/systemd/system/bhttp-extra-*.service; do [[ -e "$f" ]] || continue; systemctl enable "$(basename "$f")" 2>/dev/null || true; systemctl start "$(basename "$f")" 2>/dev/null || echo "Aviso: no inició $(basename "$f")"; done
echo -e "$GREEN[OK]$NC Instalación/actualización completada; configuración conservada."
echo "Menú: bhttp | Unidad: bhttp.service | Configuración: $F"
systemctl --no-pager --full status bhttp.service || true
