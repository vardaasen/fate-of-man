#!/usr/bin/env bash
# Lokal agent-isolasjon i macOS-VM med Tart (T2-flyt, ADR-005).
#
# Hovedrepoet deles skrivebeskyttet (:ro) inn i VM-en. Agenten arbeider i en egen
# klone på VM-ens disk (~/work/<reponavn>) og leverer bare commits. Verten henter
# og kontrollerer commitene med `fate merge --from ssh://...`.
#
# Skriptet håndterer ikke tokens eller hemmeligheter. Tilstand (engangsnøkkel, IP)
# lagres i ${XDG_STATE_HOME:-~/.local/state}/fate-vm/<navn>/, aldri i repoet.

set -euo pipefail

FATE_VM_IMAGE="${FATE_VM_IMAGE:-ghcr.io/cirruslabs/macos-golden-gate-xcode:27.2}"
FATE_VM_BOOT_TIMEOUT="${FATE_VM_BOOT_TIMEOUT:-180}"
FATE_VM_MOUNT_TIMEOUT="${FATE_VM_MOUNT_TIMEOUT:-60}"
FATE_VM_USER="admin"
STATE_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/fate-vm"
GUEST_SHARE_MAIN="/Volumes/My Shared Files/main"

usage() {
  cat >&2 <<'EOF'
Bruk:
  fate-vm.sh up <navn> <repo-katalog>
  fate-vm.sh ssh <navn> [kommando...]
  fate-vm.sh fetch-cmd <navn> <gren>
  fate-vm.sh down <navn>

Miljøvariabler:
  FATE_VM_IMAGE          OCI-image eller lokal Tart-mal (standard: ghcr.io/cirruslabs/macos-golden-gate-xcode:27.2)
  FATE_VM_BOOT_TIMEOUT   Maks sekunder å vente på IP og SSH (standard: 180)
  FATE_VM_MOUNT_TIMEOUT  Maks sekunder å vente på delt katalog i gjesten (standard: 60)
EOF
}

log() {
  printf '[fate-vm] %s\n' "$*" >&2
}

die() {
  printf '[fate-vm] FEIL: %s\n' "$*" >&2
  exit 1
}

validate_name() {
  local name="$1"
  if [[ -z "$name" || ! "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
    die "Ugyldig VM-navn: '$name' (bruk bare bokstaver, tall, '.', '_' og '-')."
  fi
}

sh_quote() {
  local s="$1"
  printf "'%s'" "${s//\'/\'\\\'\'}"
}

state_dir_for() {
  printf '%s/%s\n' "$STATE_ROOT" "$1"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "'$1' finnes ikke i PATH."
}

ssh_key_exec() {
  local key="$1"
  local ip="$2"
  shift 2
  ssh \
    -i "$key" \
    -o IdentitiesOnly=yes \
    -o IdentityAgent=none \
    -o BatchMode=yes \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=10 \
    -o LogLevel=ERROR \
    "${FATE_VM_USER}@${ip}" "$@"
}

install_ephemeral_ssh_key() {
  local key="$1"
  local ip="$2"
  local pubkey remote_cmd
  pubkey="$(cat "${key}.pub")"
  remote_cmd="mkdir -p ~/.ssh && chmod 700 ~/.ssh && printf '%s\n' '$pubkey' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"

  if command -v sshpass >/dev/null 2>&1; then
    sshpass -p admin ssh \
      -o IdentityAgent=none \
      -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null \
      -o ConnectTimeout=10 \
      -o LogLevel=ERROR \
      -o PreferredAuthentications=password \
      -o PubkeyAuthentication=no \
      "${FATE_VM_USER}@${ip}" "$remote_cmd" >/dev/null
  elif command -v expect >/dev/null 2>&1; then
    expect -f - "$ip" "$remote_cmd" "$FATE_VM_USER" >/dev/null <<'EOF'
set timeout 30
set ip [lindex $argv 0]
set cmd [lindex $argv 1]
set user [lindex $argv 2]
log_user 0
spawn ssh -o IdentityAgent=none -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -o LogLevel=ERROR -o PreferredAuthentications=password -o PubkeyAuthentication=no $user@$ip $cmd
expect {
  -re "(?i)password:" {
    send "admin\r"
    exp_continue
  }
  eof
}
catch wait result
exit [lindex $result 3]
EOF
  else
    die "Verken sshpass eller expect er tilgjengelig for første SSH-nøkkeloppsett."
  fi
}

check_container_not_running() {
  if command -v container >/dev/null 2>&1; then
    local status_out rc=0
    status_out="$(container system status 2>&1)" || rc=$?
    if [[ "$rc" -eq 0 ]] || { printf '%s\n' "$status_out" | grep -qi 'running' && ! printf '%s\n' "$status_out" | grep -qi 'not running'; }; then
      die "Apple container-tjenesten kjører (holder vmnet-subnettet). Kjør 'container system stop' først."
    fi
  fi
}

vm_exists_local() {
  local vm_name="$1"
  tart list --source local --quiet 2>/dev/null | grep -Fxq "$vm_name"
}

image_exists_local() {
  local image="$1"
  tart list --quiet 2>/dev/null | grep -Fxq "$image"
}

stop_vm_if_present() {
  local vm_name="$1"
  local pid_file="${2:-}"

  if vm_exists_local "$vm_name"; then
    tart stop "$vm_name" >/dev/null 2>&1 || true
  fi

  if [[ -n "$pid_file" && -f "$pid_file" ]]; then
    local pid
    pid="$(cat "$pid_file" 2>/dev/null || true)"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      local i
      for ((i = 0; i < 30; i++)); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 1
      done
    fi
  fi

  local j
  for ((j = 0; j < 30; j++)); do
    if ! tart list --source local 2>/dev/null | awk -v name="$vm_name" '$2 == name && $NF == "running" { found=1 } END { exit !found }'; then
      break
    fi
    sleep 1
  done
}

cmd_up() {
  if [[ "$#" -ne 2 ]]; then
    die "Bruk: fate-vm.sh up <navn> <repo-katalog>"
  fi

  local vm_name="$1"
  local repo_arg="$2"
  validate_name "$vm_name"

  [[ -d "$repo_arg" ]] || die "Repo-katalogen finnes ikke: $repo_arg"
  local repo_dir repo_name
  repo_dir="$(cd "$repo_arg" && pwd -P)"
  [[ -e "$repo_dir/.git" ]] || die "Ikke et git-repo: $repo_dir"
  repo_name="$(basename "$repo_dir")"

  require_cmd tart
  require_cmd git
  require_cmd ssh
  require_cmd ssh-keygen
  require_cmd nc
  if ! command -v sshpass >/dev/null 2>&1 && ! command -v expect >/dev/null 2>&1; then
    die "Verken sshpass eller expect finnes i PATH."
  fi

  check_container_not_running

  if vm_exists_local "$vm_name"; then
    die "VM-en '$vm_name' finnes allerede. Kjør 'fate-vm.sh down $vm_name' først."
  fi

  if ! image_exists_local "$FATE_VM_IMAGE"; then
    printf '[fate-vm] Image mangler lokalt: %s\n' "$FATE_VM_IMAGE" >&2
    printf '[fate-vm] Last ned manuelt først:\n  tart pull %s\n' "$FATE_VM_IMAGE" >&2
    exit 1
  fi

  local state_dir key ssh_log tart_log pid_file
  state_dir="$(state_dir_for "$vm_name")"
  mkdir -p "$STATE_ROOT"
  rm -rf "$state_dir"
  mkdir -p "$state_dir"
  chmod 700 "$state_dir"

  key="$state_dir/id_ed25519"
  ssh_log="$state_dir/ssh.log"
  tart_log="$state_dir/tart.log"
  pid_file="$state_dir/pid"
  : >"$ssh_log"

  ssh-keygen -t ed25519 -N "" -f "$key" -q
  chmod 600 "$key"

  local vm_created=0 up_ok=0
  cleanup_up_on_exit() {
    if [[ "$up_ok" -eq 0 && "$vm_created" -eq 1 ]]; then
      log "Oppsett feilet; rydder opp VM '$vm_name' (logger beholdes i $state_dir)."
      stop_vm_if_present "$vm_name" "$pid_file"
      tart delete "$vm_name" >/dev/null 2>&1 || true
    fi
  }
  trap cleanup_up_on_exit EXIT

  log "Kloner $FATE_VM_IMAGE -> $vm_name"
  tart clone "$FATE_VM_IMAGE" "$vm_name" >&2
  vm_created=1
  tart set "$vm_name" --random-mac --random-serial >&2

  log "Starter $vm_name (--no-graphics, main -> ${repo_dir}:ro)"
  tart run --no-graphics --dir="main:${repo_dir}:ro" "$vm_name" >"$tart_log" 2>&1 &
  local tart_pid=$!
  printf '%s\n' "$tart_pid" >"$pid_file"

  local start_ts now_ts elapsed ip="" resolver="none"
  start_ts="$(date +%s)"

  while true; do
    now_ts="$(date +%s)"
    elapsed=$((now_ts - start_ts))
    if (( elapsed > FATE_VM_BOOT_TIMEOUT )); then
      die "Tidsavbrudd ved oppstart av '$vm_name' (${elapsed}s, ip=${ip:-none}, resolver=$resolver). Se $tart_log og $ssh_log."
    fi
    if ! kill -0 "$tart_pid" 2>/dev/null; then
      die "VM-prosessen for '$vm_name' avsluttet uventet. Se $tart_log."
    fi

    ip="$(tart ip "$vm_name" --resolver agent --wait 5 2>/dev/null || true)"
    if [[ -n "$ip" ]]; then
      resolver="agent"
    else
      ip="$(tart ip "$vm_name" --resolver dhcp 2>/dev/null || true)"
      if [[ -n "$ip" ]]; then
        resolver="dhcp"
      else
        resolver="none"
      fi
    fi

    if [[ -n "$ip" ]] && nc -z -w 2 "$ip" 22 >/dev/null 2>&1; then
      if install_ephemeral_ssh_key "$key" "$ip" 2>>"$ssh_log"; then
        if ssh_key_exec "$key" "$ip" "echo ok" </dev/null 2>>"$ssh_log" | grep -Fxq "ok"; then
          now_ts="$(date +%s)"
          elapsed=$((now_ts - start_ts))
          break
        fi
      fi
    fi
    sleep 2
  done

  printf '%s\n' "$ip" >"$state_dir/ip"
  printf '%s\n' "$repo_name" >"$state_dir/repo_name"
  log "SSH klar for '$vm_name' (${elapsed}s, ip=$ip, resolver=$resolver)"

  local mounted=0 i
  for ((i = 0; i < FATE_VM_MOUNT_TIMEOUT; i++)); do
    if ssh_key_exec "$key" "$ip" "test -e $(sh_quote "$GUEST_SHARE_MAIN/.git")" </dev/null 2>>"$ssh_log"; then
      mounted=1
      break
    fi
    sleep 1
  done
  [[ "$mounted" -eq 1 ]] || die "Delt hovedrepo ble ikke montert på $GUEST_SHARE_MAIN innen ${FATE_VM_MOUNT_TIMEOUT}s."

  log "Kloner hovedrepo til ~/work/$repo_name inne i VM-en"
  local guest_clone_cmd
  guest_clone_cmd="set -e; git config --global --add safe.directory $(sh_quote "$GUEST_SHARE_MAIN"); mkdir -p ~/work; rm -rf ~/work/$(sh_quote "$repo_name"); git clone -q $(sh_quote "$GUEST_SHARE_MAIN") ~/work/$(sh_quote "$repo_name")"
  ssh_key_exec "$key" "$ip" "$guest_clone_cmd" </dev/null

  up_ok=1
  trap - EXIT
  log "Klar: VM='$vm_name' ip=$ip klone=~/work/$repo_name"
  log "Neste steg: fate-vm.sh ssh $vm_name"
}

cmd_ssh() {
  if [[ "$#" -lt 1 ]]; then
    die "Bruk: fate-vm.sh ssh <navn> [kommando...]"
  fi

  local vm_name="$1"
  shift
  validate_name "$vm_name"

  local state_dir key ip_file ip
  state_dir="$(state_dir_for "$vm_name")"
  key="$state_dir/id_ed25519"
  ip_file="$state_dir/ip"
  [[ -f "$key" && -f "$ip_file" ]] || die "Fant ikke aktiv tilstand for '$vm_name' i $state_dir. Kjør 'fate-vm.sh up' først."
  ip="$(cat "$ip_file")"

  exec ssh \
    -i "$key" \
    -o IdentitiesOnly=yes \
    -o IdentityAgent=none \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=10 \
    -o LogLevel=ERROR \
    "${FATE_VM_USER}@${ip}" "$@"
}

cmd_fetch_cmd() {
  if [[ "$#" -ne 2 ]]; then
    die "Bruk: fate-vm.sh fetch-cmd <navn> <gren>"
  fi

  local vm_name="$1"
  local branch="$2"
  validate_name "$vm_name"
  [[ -n "$branch" ]] || die "Grennavn kan ikke være tomt."

  local state_dir key ip_file repo_name_file ip repo_name ssh_cmd url
  state_dir="$(state_dir_for "$vm_name")"
  key="$state_dir/id_ed25519"
  ip_file="$state_dir/ip"
  repo_name_file="$state_dir/repo_name"
  [[ -f "$key" && -f "$ip_file" && -f "$repo_name_file" ]] || die "Fant ikke aktiv tilstand for '$vm_name' i $state_dir."

  ip="$(cat "$ip_file")"
  repo_name="$(cat "$repo_name_file")"
  ssh_cmd="ssh -i $(sh_quote "$key") -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
  url="ssh://${FATE_VM_USER}@${ip}/~/work/${repo_name}"

  printf 'GIT_SSH_COMMAND=%s fate merge %s --from %s\n' \
    "$(sh_quote "$ssh_cmd")" \
    "$(sh_quote "$branch")" \
    "$(sh_quote "$url")"
}

cmd_down() {
  if [[ "$#" -ne 1 ]]; then
    die "Bruk: fate-vm.sh down <navn>"
  fi

  local vm_name="$1"
  validate_name "$vm_name"

  local state_dir pid_file
  state_dir="$(state_dir_for "$vm_name")"
  pid_file="$state_dir/pid"

  if command -v tart >/dev/null 2>&1; then
    stop_vm_if_present "$vm_name" "$pid_file"
    if vm_exists_local "$vm_name"; then
      log "Sletter VM '$vm_name'"
      tart delete "$vm_name" >&2
    else
      log "VM '$vm_name' finnes ikke lokalt."
    fi
  fi

  if [[ -d "$state_dir" ]]; then
    log "Fjerner tilstand og engangsnøkkel i $state_dir"
    rm -rf "$state_dir"
  fi
}

main() {
  if [[ "$#" -lt 1 ]]; then
    usage
    exit 2
  fi

  local subcmd="$1"
  shift
  case "$subcmd" in
    up) cmd_up "$@" ;;
    ssh) cmd_ssh "$@" ;;
    fetch-cmd) cmd_fetch_cmd "$@" ;;
    down) cmd_down "$@" ;;
    -h|--help|help) usage ;;
    *)
      usage
      die "Ukjent underkommando: $subcmd"
      ;;
  esac
}

main "$@"
