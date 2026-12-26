#!/usr/bin/env bash
# Run from a Linux host with access to the attached iPhone and its existing SSH service.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
user=${IOS_SSH_USER:-mobile}
device_port=${IOS_SSH_DEVICE_PORT:-22}
local_port=${IOS_SSH_LOCAL_PORT:-}
explicit_port=$local_port
# Validated on Dopamine rootless: the SSH home staging area is executable,
# while /tmp on this device is denied by the host execution policy.
test_location=${IOS_SSH_TEST_LOCATION:-home}
case "$test_location" in
    tmp|home) ;;
    *) echo 'IOS_SSH_TEST_LOCATION must be tmp or home.' >&2; exit 1 ;;
esac
for name in snowabi-ios hello.elf cprog.elf semantics.elf; do
    [[ -f build/$name ]] || { echo "Missing build/$name"; exit 1; }
done
for cmd in idevice_id iproxy ssh tar python3; do command -v "$cmd" >/dev/null; done
devices=$(idevice_id -l) || { echo "Cannot access usbmuxd. Run on the USB-connected host."; exit 1; }
mapfile -t ids <<<"$devices"
if [[ ${#ids[@]} != 1 || -z ${ids[0]} ]]; then
    echo "Attach only the intended iPhone and unlock/trust the host."
    exit 1
fi
temp=$(mktemp -d)
proxy_pid=
cleanup() {
    if [[ -n $proxy_pid ]]; then kill "$proxy_pid" 2>/dev/null || true; wait "$proxy_pid" 2>/dev/null || true; fi
    rm -f -- "$temp/iproxy.log"
    rmdir -- "$temp"
}
trap cleanup EXIT
# Ask the OS for a free loopback port. Retry if another process claims it
# between releasing the probe socket and starting iproxy.
started=0
for attempt in 1 2 3 4 5; do
    if [[ -z $explicit_port ]]; then
        local_port=$(python3 - <<'PYPORT'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PYPORT
)
    fi
    iproxy -s 127.0.0.1 -u "${ids[0]}" "$local_port:$device_port" >"$temp/iproxy.log" 2>&1 &
    proxy_pid=$!
    sleep 1
    if kill -0 "$proxy_pid" 2>/dev/null &&
       ! grep -Eqi 'error creating socket|address already in use|bind.*failed' "$temp/iproxy.log"; then
        started=1
        break
    fi
    cat "$temp/iproxy.log" >&2
    kill "$proxy_pid" 2>/dev/null || true
    wait "$proxy_pid" 2>/dev/null || true
    proxy_pid=
    if [[ -n $explicit_port ]]; then
        echo "Cannot start iproxy on specified port $local_port. Unset IOS_SSH_LOCAL_PORT to auto-select a port." >&2
        exit 1
    fi
done
if [[ $started != 1 ]]; then
    echo "Could not start USB SSH forwarding after five attempts." >&2
    exit 1
fi
echo "USB forwarding: 127.0.0.1:$local_port -> iPhone:$device_port"
target="$user@127.0.0.1"
sshopts=(-p "$local_port" -o ConnectTimeout=6 -o HostKeyAlias="snowabi-${ids[0]}")
# Open one SSH session. Stream only the four test files via a tar pipe.
# The remote script checks the hardware before creating a temporary test directory.
remote_script=$(cat <<'REMOTE'
set -eu
# Non-interactive SSH shells may omit sbin and rootless jailbreak paths.
export PATH="${PATH:-/usr/bin:/bin}:/usr/sbin:/sbin:/var/jb/usr/bin:/var/jb/bin:/var/jb/usr/sbin:/var/jb/sbin"
model=
if command -v sysctl >/dev/null 2>&1; then
    model=$(sysctl -n hw.machine 2>/dev/null) || model=
fi
if [ -z "$model" ]; then
    model=$(uname -m 2>/dev/null) || model=
fi
printf 'Device model: %s\n' "$model"
if [ "$model" != iPhone8,1 ]; then
    echo "Expected iPhone 6s (iPhone8,1); stopped."
    exit 2
fi
uname -a
case "$test_location" in
    tmp) testdir=$(mktemp -d /tmp/snowabi.XXXXXX) ;;
    home) testdir=$(mktemp -d "$HOME/.snowabi.XXXXXX") ;;
esac
printf 'Test directory: %s\n' "$testdir"
cd "$testdir"
trap 'rm -f snowabi-ios hello.elf cprog.elf semantics.elf; cd /; rmdir "$testdir"' EXIT
tar -xf -
chmod u+x snowabi-ios
# Without an ELF argument the runner prints usage and returns 125, before
# allocating guest memory or executing guest code. Isolate native startup.
printf 'Checking native Mach-O startup (without a guest ELF)...\n'
set +e
startup_output=$(./snowabi-ios 2>&1)
startup_status=$?
set -e
printf '%s\nnative startup exit: %s\n' "$startup_output" "$startup_status"
if [ "$startup_status" != 125 ]; then
    if [ "$startup_status" = 137 ]; then
        echo 'Native runner received SIGKILL before the guest test. Check iOS crash/device logs for the termination reason (including code signing or resource limits).' >&2
    else
        echo 'Native runner did not complete its usage probe. Check the exit status and diagnostic above.' >&2
    fi
    exit 5
fi
case "$startup_output" in
    *usage:*) ;;
    *) echo 'Native runner returned 125 without its expected usage message.' >&2; exit 5 ;;
esac
printf 'Native startup passed. Running guest tests...\n'
set +e
output=$(printf A | ./snowabi-ios ./hello.elf X)
hello_status=$?
set -e
printf '%s\nhello exit: %s\n' "$output" "$hello_status"
[ "$hello_status" != 137 ] || echo 'Guest test received SIGKILL after successful native startup; check iOS device logs.' >&2
[ "$hello_status" = 7 ] && [ "$output" = 'hello from AArch64 Linux' ] || exit 3
output=$(./snowabi-ios ./cprog.elf)
printf '%s\n' "$output"
[ "$output" = 'freestanding C OK' ] || exit 4
./snowabi-ios ./semantics.elf
echo 'All three iPhone 6s smoke tests passed.'
REMOTE
)
# The value was restricted to two literal tokens above.
remote_script="test_location=$test_location"$'\n'"$remote_script"
# ssh prompts for the existing account's authentication if needed.
tar -C build -cf - snowabi-ios hello.elf cprog.elf semantics.elf | ssh "${sshopts[@]}" "$target" "$remote_script"
