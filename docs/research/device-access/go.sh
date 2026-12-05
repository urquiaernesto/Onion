#!/bin/bash
# go.sh "<KEYS>" <wait seconds> <shot name>
S=$(dirname "$0"); "$S/dev.sh" "sh /tmp/k.sh $1; sleep $2; ps | grep -v '\[' | awk '{print \$4,\$5,\$6}' | grep -v -E 'ps|awk|grep|dropbear|sh /tmp|sleep|wpa_|udhcpc|init|^-/bin|/dev/l' | tr '\n' ';'" | tail -1; echo; "$S/shot.sh" "$3"
