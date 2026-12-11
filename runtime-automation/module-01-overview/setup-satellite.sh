#!/bin/sh
set -eu
set +x

case ${GUID:-} in
  ''|*[!a-z0-9]*) echo 'Module 01 requires a valid lab GUID' >&2; exit 1 ;;
esac

# Both the Showroom setup and QA run this on the Satellite host. Whoever
# starts first prepares rhel2; the other waits and reuses the completed setup.
# /run avoids carrying a completion marker across a Satellite reboot.
state_dir="/run/lb1141-module01-${GUID}"
mkdir -p -m 0700 "$state_dir"
exec 9>"$state_dir/lock"
flock -w 300 9 || { echo 'Timed out waiting for Module 01 setup on Satellite' >&2; exit 1; }

rhel2() {
  ssh -o 'StrictHostKeyChecking no' -o ConnectTimeout=10 "root@rhel-${GUID}-2" "$@"
}

if [ ! -f "$state_dir/prepared" ]; then
  echo 'Starting module called 01' >> /tmp/progress.log
  regscript=$(hammer host-registration generate-command --activation-key RHEL10 --setup-insights 1 --insecure 1 --force 1)
  [ -n "$regscript" ] || { echo 'Satellite returned an empty registration command' >&2; exit 1; }
  rhel2 "$regscript" >/dev/null
  rhel2 dnf downgrade -y polkit
  rhel2 dnf install -y libvpx-1.14.1-2.el10
  touch "$state_dir/prepared"
fi

# QA does this separately so it can recover the known stale machine-ID error.
if [ "${LB1141_PREPARE_ONLY:-0}" != 1 ]; then
  rhel2 insights-client
fi
