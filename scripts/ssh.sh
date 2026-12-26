#!/bin/bash
# ssh.sh [command]: log in to the running system as root over USB.
# The host key is new on every RAM boot, so it isn't checked.
exec ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
	"root@fe80::5a:42ff:fe00:1%$("$(dirname "$0")/usb-if.sh")" "$@"
