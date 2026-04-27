#!/bin/bash
#
# Wraps systemd init with a small amount of container setup needed on exe.dev.

echo "Docker users can use Ctrl-P Ctrl-Q to detach."

if [[ $$ != 1 ]]; then
    echo "Must be run as pid 1 for systemd to start."
    exit 1
fi

mkdir -p /run/systemd
if [[ ! -f /sys/fs/cgroup/cgroup.controllers ]]; then
    mount -t cgroup2 none /sys/fs/cgroup
fi

if [[ -w /proc/sys/net/ipv4/ip_unprivileged_port_start ]]; then
    printf '0\n' >/proc/sys/net/ipv4/ip_unprivileged_port_start
fi
if [[ -w /proc/sys/net/ipv6/ip_unprivileged_port_start ]]; then
    printf '0\n' >/proc/sys/net/ipv6/ip_unprivileged_port_start
fi

mount -o remount,rw /proc/sys

echo "Starting systemd..."
exec /sbin/init --log-target=syslog --show-status=true
