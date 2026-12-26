#!/bin/bash
# Print the name of the network interface that belongs to the phone.
MAC=02:00:00:00:42:02
if [ -d /sys/class/net ]; then
	name=$(grep -l "$MAC" /sys/class/net/*/address | cut -d/ -f5)
else
	name=$(ifconfig | awk -v mac="$MAC" '/^[a-z]/ {sub(":", "", $1); name = $1} $0 ~ mac {print name}')
fi
[ -n "$name" ] || { echo "Can't find the phone's USB network" >&2; exit 1; }
echo "$name"
