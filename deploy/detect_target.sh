# shellcheck shell=sh

detect_target() {
  if docker ps --format '{{.Names}}' | grep -qx wished-caddy; then
    echo shared-host
  else
    echo dedicated
  fi
}
