#!/bin/bash
# dev.sh '<remote command>': runs one command on the Miyoo Mini Plus. The
# whole ssh session dies after 40 s.
#
# The address is MIYOO_IP, else the first of 192.168.86.201 and
# 192.168.86.79 whose ssh port answers. The command runs only on a device
# whose /tmp/deviceModel is 354 (a Mini Plus): anything else exits 97 and
# runs nothing.
S=$(cd "$(dirname "$0")" && pwd)
guard='[ "$(cat /tmp/deviceModel 2>/dev/null)" = 354 ] || { echo "dev.sh: not a Miyoo Mini Plus (deviceModel $(cat /tmp/deviceModel 2>/dev/null))" >&2; exit 97; }'
for ip in ${MIYOO_IP:-192.168.86.201 192.168.86.79}; do
	if [ -z "${MIYOO_IP:-}" ] && ! perl -e 'alarm 4; exec @ARGV' bash -c "exec 3<> /dev/tcp/$ip/22" 2> /dev/null; then
		continue
	fi
	exec perl -e 'alarm 40; exec @ARGV' expect "$S/dev.exp" "$S/known_hosts" "$ip" "$guard; $1"
done
echo "dev.sh: no device at ${MIYOO_IP:-192.168.86.201 or 192.168.86.79}: set MIYOO_IP" >&2
exit 1
