#!/bin/bash
. /bb/env.sh
mkdir -p /bb/out
old 2>&1 | head -2; new 2>&1 | head -1
old 2>&1 | sed -n '/Currently defined/,$p' | tail -n +2 | tr -d ' \t\n' | tr ',' '\n' | sort -u > /bb/out/applets-old.txt
new --list | sort -u > /bb/out/applets-new.txt
wc -l /bb/out/applets-old.txt /bb/out/applets-new.txt
echo "in old, missing in new:"; comm -23 /bb/out/applets-old.txt /bb/out/applets-new.txt | tr '\n' ' '; echo
echo "syntax pass:"
cd /root/workspace
: > /bb/out/syntax.txt
git ls-files 'static/*.sh' 'static/**/*.sh' | sort -u > /bb/out/scripts.txt
n=0
while IFS= read -r f; do
  n=$((n+1))
  she=$(head -c 64 "$f" | head -1)
  o=$(old sh -n "$f" 2>&1); ro=$?
  w=$(new sh -n "$f" 2>&1); rw=$?
  [ $ro -eq 0 ] && [ $rw -eq 0 ] || printf '%s\t%s\told=%s new=%s\t%s | %s\n' "$f" "$she" "$ro" "$rw" "$o" "$w" >> /bb/out/syntax.txt
done < /bb/out/scripts.txt
echo "scripts=$n failing-in-either=$(wc -l < /bb/out/syntax.txt)"
cut -c1-300 /bb/out/syntax.txt
