#!/bin/bash
# scan.sh

trap "tput cnorm; exit" INT TERM EXIT

# ─────────────────────────────────────────────────────────────
# Color helpers
# ─────────────────────────────────────────────────────────────

# Usage: c COLOR "text"
c() {
  local color="$1"
  shift
  echo -ne "${color}$*${C_RST}"
}

C_RST="\e[0m"

C_GRY="\e[38;5;245m"
C_RED="\e[31m"
C_GRN="\e[32m"
C_YLW="\e[33m"
C_BLU="\e[94m"
C_MAG="\e[95m"

# ─────────────────────────────────────────────────────────────
# Expand a single IP spec into individual IPs
# Supports:
#  - Single IP: 192.168.29.5
#  - Dash range: 192.168.29.200-209
#  - Brace form: 192.168.29.{200..209}
# ─────────────────────────────────────────────────────────────
expand_spec() {
  local spec="$1"

  # Brace expansion
  if [[ "$spec" == *'{'* && "$spec" == *'}'* ]]; then
    eval echo "$spec"
    return
  fi

  # Dash range in last octet
  if [[ "$spec" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\.([0-9]+)-([0-9]+)$ ]]; then
    local base="${BASH_REMATCH[1]}"
    local start="${BASH_REMATCH[2]}"
    local end="${BASH_REMATCH[3]}"

    if (( start <= end )); then
      for ((i=start; i<=end; i++)); do
        echo "$base.$i"
      done
    else
      for ((i=start; i>=end; i--)); do
        echo "$base.$i"
      done
    fi
    return
  fi

  # Single IP
  echo "$spec"
}

# ─────────────────────────────────────────────────────────────
# Main scan function
# ─────────────────────────────────────────────────────────────
scan() {
  local specs=("$@")
  local ips=()
  local output

  # Expand all specs
  for spec in "${specs[@]}"; do
    while IFS= read -r ip; do
      [[ -n "$ip" ]] && ips+=("$ip")
    done < <(expand_spec "$spec")
  done

  (( ${#ips[@]} == 0 )) && return

  output=$(
    (
      for ip in "${ips[@]}"; do
        (
          local start_sec end_sec
          local start_time start_clock end_clock duration
          local status ip_col mac

          start_time="$(c "$C_MAG" "$(date +'%d/%m/%Y')")"
          start_clock="$(c "$C_YLW" "$(date +'%H:%M:%S')")"
          start_sec=$(date +%s)

          if ping -c 1 -W 1 "$ip" &>/dev/null; then
            status="$(c "$C_GRN" "RUNNING")"
            ip_col="$(c "$C_BLU" "$ip")"
          else
            status="$(c "$C_RED" "OFFLINE")"
            ip_col="$(c "$C_RED" "$ip")"
          fi

          end_sec=$(date +%s)
          end_clock="$(c "$C_YLW" "$(date +'%H:%M:%S')")"
          printf -v duration "$(c "$C_MAG" "%02ds")" $((end_sec - start_sec))

          mac=$(arp -n "$ip" | awk '/:/{print toupper($3)}')
          if [[ -z "$mac" ]]; then
            mac="$(c "$C_RED" "--:--:--:--:--:--")"
          else
            mac="$(c "$C_BLU" "$mac")"
          fi

          echo -e \
            "$start_time $(c "$C_GRY" "[")$start_clock $(c "$C_GRY" "-") $end_clock$(c "$C_GRY" "]")" \
            "$(c "$C_GRY" ":") $duration" \
            "$(c "$C_GRY" "→") $mac" \
            "$(c "$C_GRY" "@") $ip_col" \
            "$(c "$C_GRY" "→") $status"
        ) &
      done
      wait
    ) | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n
  )

  # Render output atomically
  tput civis
  printf "\033[H"
  echo -e "$output"
}

# ─────────────────────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────────────────────
scan_ips=(
  "192.168.29.100"
  "192.168.29.200-209"
)

# ─────────────────────────────────────────────────────────────
# Loop
# ─────────────────────────────────────────────────────────────
while true; do
  scan "${scan_ips[@]}"
  sleep 1
done
