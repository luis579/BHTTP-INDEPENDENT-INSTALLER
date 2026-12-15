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
ufw_active(){ command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; }
ufw_open(){ local p="$1" managed=/etc/bhttp/ufw-managed-ports; if ufw_active; then
 if ufw status 2>/dev/null | grep -Eq "^[[:space:]]*$p/tcp([[:space:]]|$)"; then
  echo "UFW: ya existía una regla TCP para $p; se conserva."
 elif ufw allow "$p/tcp" comment 'ANTONIO-MX-BHTTP' >/dev/null; then
  install -d -m 0755 /etc/bhttp; touch "$managed"; grep -Fxq "$p" "$managed" 2>/dev/null || printf '%s\n' "$p" >> "$managed"
  echo "UFW: regla TCP $p agregada y registrada."
 else echo "AVISO: no se pudo agregar la regla UFW para $p."; fi
 else echo "UFW no está activo; no se modificó el firewall local. Revisa también el firewall del proveedor."; fi; }
ufw_remove_owned(){ local p="$1" managed=/etc/bhttp/ufw-managed-ports tmp
 [[ -f "$managed" ]] || return 0
 if grep -Fxq "$p" "$managed"; then
  if ufw_active; then
   # Nunca borrar una regla TCP genérica: exigir que conserve nuestra marca.
   if ufw status 2>/dev/null | grep -Eq "^[[:space:]]*${p}/tcp[[:space:]].*# ANTONIO-MX-BHTTP([[:space:]]|$)"; then
    if ! ufw --force delete allow "$p/tcp" comment 'ANTONIO-MX-BHTTP' >/dev/null 2>&1; then
     echo "Aviso: no se pudo retirar la regla UFW propia $p/tcp; se conserva el registro."; return 0
    fi
   else
    echo "UFW: no se encontró la regla marcada como propia para $p; no se borró ninguna regla."
   fi
  fi
  tmp="$(mktemp /etc/bhttp/ufw-managed.XXXX)"
  grep -Fxv "$p" "$managed" > "$tmp" || true
  chmod 0600 "$tmp"; mv "$tmp" "$managed"
 fi
}
add(){
 load || return
 local p unit conf tmp i
 read -rp "Puerto adicional: " p
 valid "$p" || { echo "Puerto inválido (1-65535)."; return; }
 [[ "$p" != "$BHTTP_PORT" && ! -e "/etc/bhttp/extra-$p.conf" && ! -e "$D/bhttp-extra-$p.service" ]] || { echo "Ese puerto ya está configurado."; return; }
 busy "$p" && { echo "Puerto TCP $p ocupado; no se modificó el proceso que lo utiliza."; return; }
 conf="/etc/bhttp/extra-$p.conf"; unit="$D/bhttp-extra-$p.service"
 tmp="$(mktemp /etc/bhttp/extra-$p.conf.XXXX)"
 printf 'EXTRA_PORT=%s\nEXTRA_BACKEND=%s\nSESSION_TTL=%s\nMAX_SESSIONS=%s\n' "$p" "$BACKEND_PORT" "$SESSION_TTL" "$MAX_SESSIONS" > "$tmp"
 chmod 0600 "$tmp"; mv "$tmp" "$conf"
 cat > "$unit" <<EXTRA
[Unit]
Description=Antonio MX BHTTP adicional $p
After=network-online.target
Wants=network-online.target
[Service]
Type=simple
EnvironmentFile=$conf
ExecStart=/usr/local/bin/superflash-bhttp-server --listen 0.0.0.0 --port \$EXTRA_PORT --backend-host 127.0.0.1 --backend-port \$EXTRA_BACKEND --session-ttl \$SESSION_TTL --max-sessions \$MAX_SESSIONS --request-timeout 30 --read-wait-ms 2 --sequence-wait 6 --max-requests-per-conn 2048
Restart=always
RestartSec=2
TimeoutStopSec=15
KillSignal=SIGTERM
LimitNOFILE=262144
TasksMax=8192
[Install]
WantedBy=multi-user.target
EXTRA
 chmod 0644 "$unit"
 systemctl daemon-reload
 systemctl reset-failed "bhttp-extra-$p.service" 2>/dev/null || true
 if ! systemctl enable --now "bhttp-extra-$p.service"; then
  echo "ERROR: systemd no pudo iniciar BHTTP en el puerto $p."
  journalctl -u "bhttp-extra-$p.service" -n 30 --no-pager 2>/dev/null || true
  systemctl disable --now "bhttp-extra-$p.service" 2>/dev/null || true
  rm -f "$unit" "$conf"; systemctl daemon-reload; return 1
 fi
 for i in 1 2 3 4 5; do
  if systemctl is-active --quiet "bhttp-extra-$p.service" && ss -H -ltn "sport = :$p" 2>/dev/null | grep -q .; then break; fi
  sleep 1
 done
 if ! systemctl is-active --quiet "bhttp-extra-$p.service" || ! ss -H -ltn "sport = :$p" 2>/dev/null | grep -q .; then
  echo "ERROR: no se confirmó el listener TCP $p; se revierte esta instancia."
  journalctl -u "bhttp-extra-$p.service" -n 30 --no-pager 2>/dev/null || true
  systemctl disable --now "bhttp-extra-$p.service" 2>/dev/null || true
  rm -f "$unit" "$conf"; systemctl daemon-reload; return 1
 fi
 echo "BHTTP adicional: servicio ACTIVO y listener TCP $p confirmado."
 ufw_open "$p"
 echo "Destino: 127.0.0.1:$BACKEND_PORT | Inicio automático: habilitado."
 echo "El firewall externo del proveedor puede requerir una regla TCP $p."
}
remove(){
 local p
 read -rp "Puerto adicional a eliminar: " p
 [[ "$p" =~ ^[0-9]+$ && -e "$D/bhttp-extra-$p.service" ]] || { echo "No existe esa instancia BHTTP adicional."; return; }
 systemctl disable --now "bhttp-extra-$p.service" 2>/dev/null || true
 rm -f "$D/bhttp-extra-$p.service" "/etc/bhttp/extra-$p.conf"
 systemctl daemon-reload
 ufw_remove_owned "$p"
 echo "Instancia BHTTP $p eliminada. No se modificó ningún otro servicio."
}
uninstall(){ echo -e "$Y Se eliminará exclusivamente BHTTP independiente.$N"; read -rp "Escribe ELIMINAR: " a; [[ "$a" == ELIMINAR ]] || return; if [[ -f /etc/bhttp/ufw-managed-ports ]]; then while IFS= read -r p; do [[ "$p" =~ ^[0-9]+$ ]] && ufw_remove_owned "$p"; done < /etc/bhttp/ufw-managed-ports; fi; systemctl disable --now bhttp.service 2>/dev/null || true; local f; for f in "$D"/bhttp-extra-*.service; do [[ -e "$f" ]] || continue; systemctl disable --now "$(basename "$f")" 2>/dev/null || true; rm -f "$f"; done; rm -f "$D/bhttp.service"; rm -rf "$D/bhttp.service.d" /etc/bhttp; rm -f /usr/local/bin/superflash-bhttp-server /usr/local/bin/superflash-bhttp-manager /usr/local/bin/bhttp; systemctl daemon-reload; echo "BHTTP propio eliminado. Otros servicios intactos."; exit 0; }
optimize(){ mkdir -p "$D/bhttp.service.d"; printf '[Service]\nLimitNOFILE=262144\nTasksMax=8192\nRestartSec=2\n' > "$D/bhttp.service.d/10-performance.conf"; systemctl daemon-reload; systemctl restart bhttp.service; echo "Optimización aplicada solo a bhttp.service; sin cambios globales de red."; }
dashboard(){
 load || { printf '\n%s\n' "${R}No se pudo leer $F${N}"; return; }
 local st en pid listener boot profile nofile tasks extra_file extra_port extra_backend extra_state extra_pid
 st="$(systemctl is-active bhttp.service 2>/dev/null || true)"
 en="$(systemctl is-enabled bhttp.service 2>/dev/null || true)"
 pid="$(systemctl show -p MainPID --value bhttp.service 2>/dev/null || echo 0)"
 [[ "$pid" =~ ^[0-9]+$ ]] || pid=0
 listener="INACTIVO"
 ss -H -ltn "sport = :$BHTTP_PORT" 2>/dev/null | grep -q . && listener="ACTIVO"
 boot="NO"; [[ "$en" == enabled ]] && boot="SI"
 nofile="$(systemctl show -p LimitNOFILE --value bhttp.service 2>/dev/null || echo 0)"
 tasks="$(systemctl show -p TasksMax --value bhttp.service 2>/dev/null || echo 0)"
 profile="ESTANDAR"; if [[ "$nofile" =~ ^[0-9]+$ && "$tasks" =~ ^[0-9]+$ ]] && (( nofile >= 262144 && tasks >= 8192 )); then profile="HIGH PERFORMANCE"; fi
 clear 2>/dev/null || true
 printf '\n%b╔══════════════════════════════════════════════════════════════════════╗%b\n' "$C" "$N"
 printf '%b║                 ANTONIO MX | GESTOR BHTTP INDEPENDIENTE               ║%b\n' "$C" "$N"
 printf '%b╠══════════════════════════════════════════════════════════════════════╣%b\n' "$C" "$N"
 if [[ "$st" == active ]]; then
   printf '%b║  ESTADO DEL SERVICIO :%b %-12s %bPID:%b %-10s %b║%b\n' "$C" "$G" "● ACTIVO" "$C" "$G" "$pid" "$C" "$N"
 else
   printf '%b║  ESTADO DEL SERVICIO :%b %-12s %bPID:%b %-10s %b║%b\n' "$C" "$R" "● INACTIVO" "$C" "$Y" "$pid" "$C" "$N"
 fi
 printf '%b║  LISTENER PRINCIPAL  :%b %-12s %bINICIO AUTOMÁTICO:%b %-5s %b║%b\n' "$C" "$([[ "$listener" == ACTIVO ]] && echo "$G" || echo "$R")" "$listener" "$C" "$([[ "$boot" == SI ]] && echo "$G" || echo "$R")" "$boot" "$C" "$N"
 printf '%b╠════════════════════════════════ CONFIGURACIÓN ════════════════════════╣%b\n' "$C" "$N"
 printf '%b║  BHTTP PRINCIPAL     :%b %-8s %bBACKEND SSH:%b 127.0.0.1:%-8s %b║%b\n' "$C" "$Y" "$BHTTP_PORT" "$C" "$Y" "$BACKEND_PORT" "$C" "$N"
 printf '%b║  TTL DE SESIÓN       :%b %-8s %bSESIONES MÁXIMAS:%b %-8s %b║%b\n' "$C" "$Y" "$SESSION_TTL" "$C" "$Y" "$MAX_SESSIONS" "$C" "$N"
 printf '%b║  PERFIL              :%b %-54s %b║%b\n' "$C" "$M" "$profile" "$C" "$N"
 printf '%b║  LÍMITES DEL SERVICIO:%b NOFILE=%-10s TASKS=%-10s %b║%b\n' "$C" "$Y" "$nofile" "$tasks" "$C" "$N"
 printf '%b║  ARCHIVO DE CONFIG   :%b %-54s %b║%b\n' "$C" "$Y" "$F" "$C" "$N"
 printf '%b╠════════════════════════ PUERTOS ADICIONALES ═════════════════════════╣%b\n' "$C" "$N"
 local found=0
 for extra_file in /etc/bhttp/extra-*.conf; do
   [[ -f "$extra_file" ]] || continue
   found=1
   extra_port="$(. "$extra_file"; printf '%s' "${EXTRA_PORT:-?}")"
   extra_backend="$(. "$extra_file"; printf '%s' "${EXTRA_BACKEND:-?}")"
   extra_state="INACTIVO"; extra_listener="NO"; extra_firewall="N/A"; extra_pid="0"
   if [[ "$extra_port" =~ ^[0-9]+$ ]]; then
     systemctl is-active --quiet "bhttp-extra-$extra_port.service" && extra_state="ACTIVO"
     ss -H -ltn "sport = :$extra_port" 2>/dev/null | grep -q . && extra_listener="SI"
     if ufw_active; then
       ufw status 2>/dev/null | grep -Eq "^[[:space:]]*$extra_port/tcp([[:space:]]|$)" && extra_firewall="ABIERTA" || extra_firewall="SIN REGLA"
     fi
     extra_pid="$(systemctl show -p MainPID --value "bhttp-extra-$extra_port.service" 2>/dev/null || echo 0)"
   fi
   printf '  %b%-7s%b -> SSH 127.0.0.1:%-5s | Servicio: %-8s | Listener: %-3s | UFW: %-9s | PID %s\n' "$Y" "$extra_port" "$N" "$extra_backend" "$extra_state" "$extra_listener" "$extra_firewall" "$extra_pid"
 done
 [[ "$found" == 1 ]] || printf '  %bSin puertos adicionales configurados%b\n' "$Y" "$N"
 printf '%b╠══════════════════════════════ MENÚ ══════════════════════════════════╣%b\n' "$C" "$N"
 printf '  %b[1]%b Desinstalar y eliminar BHTTP independiente\n' "$Y" "$N"
 printf '  %b[2]%b Iniciar / Reiniciar servicio\n' "$Y" "$N"
 printf '  %b[3]%b Detener servicio\n' "$Y" "$N"
 printf '  %b[4]%b Cambiar puerto BHTTP principal\n' "$Y" "$N"
 printf '  %b[5]%b Cambiar puerto SSH backend\n' "$Y" "$N"
 printf '  %b[6]%b Agregar puerto adicional BHTTP\n' "$Y" "$N"
 printf '  %b[7]%b Eliminar puerto adicional BHTTP\n' "$Y" "$N"
 printf '  %b[8]%b Ajustar máximo de sesiones\n' "$Y" "$N"
 printf '  %b[9]%b Reaplicar optimización del servicio\n' "$Y" "$N"
 printf '  %b[10]%b Autoprueba completa\n' "$Y" "$N"
 printf '  %b[0]%b Volver / Salir\n' "$Y" "$N"
 printf '%b╚══════════════════════════════════════════════════════════════════════╝%b\n' "$C" "$N"
}
while true; do
 dashboard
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
