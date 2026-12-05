#!/bin/bash
# Differential battery: the same command with the device's BusyBox 1.20.2 and with 1.37.0.
# Cases are written from the forms Onion's scripts use. $b is `old` or `new`; $0 is the same
# BusyBox as an external command (for -exec, timeout, env). Nothing here deletes: every run
# works in a fresh folder of the container's tmpfs. The `rm` applet is not compared.
. /bb/env.sh

cat > /tmp/oldbb <<X
#!/bin/bash
exec qemu-arm $base -L "$sysroot" "$sysroot/lib/ld-linux-armhf.so.3" /bb/busybox-device-1.20.2 "\$@"
X
cat > /tmp/newbb <<X
#!/bin/bash
exec qemu-arm $base /bb/busybox-new-1.37.0 "\$@"
X
chmod +x /tmp/oldbb /tmp/newbb

fixture() {
	mkdir -p "$1/roms/sub" "$1/roms/Game (USA) (Disc 2)" "$1/zip"
	cd "$1" || exit 1
	printf 'Zelda, The (USA).gba\nmario kart (Europe) (Rev 1).sfc\nFinal Fantasy VII (Disc 2).bin\n  Sonic  : The Hedgehog / 2  \n' > names.txt
	printf 'Core="gpsp"\nRomFile="a b.gba"\nRomDir="/mnt/SDCARD/Roms/GBA"\ndefault_core=gpsp\n' > game.cfg
	printf '{\n\t"label":\t"Onion OTA update",\n\t"type": 5,\n\t"launch":\t"launch.sh"\n}\n' > config.json
	printf '10 beta\n9 alpha\n100 gamma\nAlpha x\nbeta y\n' > sort.txt
	printf 'a:b:c\n1:2:3\nx : y : z\n' > cut.txt
	for f in a.gba b.GBA c.m3u "d e.gba" sub/f.bin; do printf 'data-%s' "$f" > "roms/$f"; done
	printf 'hello\n' > zip/one.txt
	printf 'world!!\n' > zip/two.txt
	(cd zip && python3 -c "import zipfile;z=zipfile.ZipFile('../t.zip','w');z.write('one.txt');z.write('two.txt');z.close()")
	touch -d '2024-01-02 03:04:05' roms/a.gba names.txt
	ln -s names.txt l1
}

cases=(
"\$b sed -E 's/\\(.*\\)//g' names.txt | \$b sed 's/\\..*\$//' | \$b sed 's/[[:space:]]*\$//'"
"\$b sed -E 's/.*(Track|Disc|Disk) ([0-9]+).*/\\2/;t;d' names.txt"
"\$b sed -n 's/\\(.*\\) (.*)/\\1/p' names.txt"
"\$b sed -ne 's/.*, \\(A\\|The\\|An\\).*/\\1/p' names.txt"
"\$b sed -e 's/\\s*:\\s*/ - /g' names.txt | \$b sed -e 's/\\//, /g' | \$b tr -cd \"A-Z a-z0-9().,_'-\""
"\$b sed '1,3d;\$d' names.txt"
"cp names.txt n2.txt; \$b sed -i 's/USA/EUR/' n2.txt; cat n2.txt"
"cp game.cfg g2.cfg; \$b sed -i '/^RomFile=/d' g2.cfg; \$b sed -i '\$ a added=1' g2.cfg; cat g2.cfg"
"\$b sed -e 's/^.*:\\s*//g' config.json | \$b sed -e 's/\\s*,\$//g' | \$b xargs | \$b awk '{ print \$2 }'"
"\$b grep 'RomFile=' game.cfg | \$b cut -d '=' -f2 | \$b grep -o '\".*\"' | \$b tr -d '\"'"
"\$b grep -q gpsp game.cfg; echo rc=\$?; \$b grep -qF 'a b.gba' game.cfg; echo rc=\$?; \$b grep -Fxq 'default_core=gpsp' game.cfg; echo rc=\$?"
"\$b grep -Eo '([0-9]+) files' <<< 'x 2 files y'; \$b grep -qE '^(Core|RomDir)=' game.cfg; echo rc=\$?"
"\$b grep -v Core game.cfg | \$b grep -i ROMDIR; \$b grep -c = game.cfg; \$b grep -n default game.cfg"
"\$b awk -F. '{print \$NF}' names.txt; \$b awk -F'=' '/default_core/{print \$2}' game.cfg"
"echo '10 20 30 40' | \$b awk -v step=3 '{printf \"%.0f\", \$1 + (\$4 - \$1) * step / 10}'"
"\$b awk -v search=type '\$0 ~ search{n=2}; n {n--; next}; 1' config.json"
"\$b awk '{split(\$0,a,\"=\"); print a[2]}' game.cfg | \$b xargs"
"echo 'a b c d e f' | \$b awk '{for(i=4;i<=NF;++i) printf \$i\" \"}'"
"\$b awk 'NR==2{print \$2}' sort.txt; \$b awk '{ s += \$1 } END { print s, NR, length(\$0), toupper(\$2), substr(\$2,2,2), index(\$2,\"e\") }' sort.txt"
"\$b awk 'BEGIN{printf \"%d %5.2f %s %x\\n\", 42.9, 3.14159, \"s\", 255; print length(\"héllo\"); print tolower(\"ABC\") ; print 7%3, 2^10, int(-3.7)}'"
"\$b awk 'BEGIN{n=split(\"a,b,,c\",p,\",\"); print n; s=\"foo bar foo\"; gsub(/foo/,\"X\",s); print s; print match(\"abcdef\",/cd/), RSTART, RLENGTH}'"
"\$b cut -d: -f1 cut.txt | \$b xargs; \$b cut -d: -f2- cut.txt; \$b cut -c 5- names.txt; \$b cut -d ' ' -f1 sort.txt"
"\$b tr -d '\"' < config.json | \$b tr -d '\\t'; echo AbC | \$b tr 'a-z' 'A-Z'; echo 'a  b' | \$b tr -s ' '"
"\$b sort sort.txt; echo --; \$b sort -n -r sort.txt; echo --; \$b sort -f sort.txt; echo --; \$b sort -t' ' -k2 sort.txt; echo --; \$b sort -u sort.txt | \$b wc -l"
"cp sort.txt s2.txt; \$b sort -f -o s2.txt s2.txt; cat s2.txt"
"\$b find roms -maxdepth 1 -type f -iname '*.gba' | \$b sort"
"\$b find roms ! -iname '*.m3u' -type f -iname 'd*.*' | \$b sed -e 's/^//' | \$b sort"
"\$b find roms -name '*.bin' -type f 2>/dev/null | \$b sort; \$b find roms -type d | \$b sort; \$b find roms -maxdepth 1 -type f -iname 'A.GBA' | \$b grep ."
"cd roms; \$b find . -name '*.gba' -type f -exec \$0 dirname {} \\; | \$b sort -t/ -k2 | \$b uniq -c; cd .."
"\$b stat -c%s roms/a.gba; \$b stat -c %s t.zip; \$b stat -c '%n %F' roms; \$b stat -c %Y roms/a.gba"
"\$b basename '/a/b/c d.gba'; \$b basename '/a/b/c d.gba' .gba; \$b dirname '/a/b/c d.gba'; \$b dirname file; \$b dirname /"
"\$b unzip -l t.zip | \$b tail -1 | \$b grep -Eo '([0-9]+) files' | \$b sed 's/[^0-9]*//g'"
"\$b unzip -l t.zip | \$b sed '1,3d;\$d' | \$b sed '\$d' | \$b sort -n -r | \$b awk '{print \$1, \$NF}'"
"mkdir u; \$b unzip -o t.zip -d u >/dev/null; echo rc=\$?; ls u; cat u/two.txt"
"\$b md5sum names.txt | \$b awk '{ print \$1; }'; \$b sha256sum names.txt | \$b cut -d' ' -f1; \$b sha1sum < names.txt"
"echo x > chk.txt; \$b sha256sum chk.txt > chk.sum; \$b sha256sum -c chk.sum; echo rc=\$?; echo y > chk.txt; \$b sha256sum -c chk.sum 2>&1; echo rc=\$?"
"\$b seq 0 5 | \$b xargs; \$b seq 1 3; \$b expr 4 + 1; \$b expr length abc; \$b expr 10 / 3"
"\$b printf '%s|%5d|%-5s|%03d|%x\\n' a 42 b 7 255; \$b printf '%b' 'a\\tb\\n'; \$b printf '%s' 'MiXed' | \$b dd conv=lcase 2>/dev/null; echo"
"\$b echo -e 'a\\tb\\033[1;34mX'; \$b echo -n no-newline; \$b echo; \$b echo -ne 'x\\n'"
"\$b head -n 2 names.txt; \$b head -1 names.txt; \$b tail -1 names.txt; \$b tail -n 2 names.txt; \$b wc -l < names.txt; \$b wc -c names.txt"
"TZ=UTC \$b date -u -d '2024-01-02 03:04:05' '+%Y-%m-%d %H:%M:%S %s'; TZ=UTC \$b date -u -d @1700000000 '+%F %T'; TZ=UTC \$b date -d '2024-01-02 03:04:05' +%s"
"\$b readlink l1; \$b realpath l1; \$b realpath roms/../names.txt"
"mkdir -p m/a; echo 1 > m/a/x; echo 2 > m/y; \$b cp -f m/y m/z; \$b cp -r m m2; \$b mv -f m/z m/w; \$b mv -n -- m/w m/y; echo rc=\$?; \$b ls -1 m m2 | \$b sort"
"mkdir -p e/d; \$b ls -a e | \$b xargs; \$b ls -A e | \$b wc -l; \$b ls -1 roms | \$b sort; \$b ls -1 roms | \$b wc -l"
"\$b touch t1; \$b test -f t1 && echo yes; \$b [ -L l1 ] && echo link; \$b mkdir -p p/q/r; \$b test -d p/q/r && echo deep"
"f=\$(\$b mktemp); [ -f \"\$f\" ] && echo made; d=\$(\$b mktemp -d); [ -d \"\$d\" ] && echo dir"
"echo 'héllo wörld' | \$b tr -cd 'a-z '; echo; echo 'Pokémon' | \$b sed 's/é/e/'; echo 'ÀB' | \$b awk '{print length(\$0)}'; echo 'ñ' | \$b wc -c"
"\$b sh -c 'a=5; b=\$((a*2+1)); echo \$b; s=\"hello world\"; echo \${s%% *} \${s#* } \${#s} \${s/world/X}; [ \"\$a\" == 5 ] && echo eq; [[ \$s == hello* ]] && echo glob'"
"\$b sh -c 'for i in 1 2 3; do case \$i in 2) continue;; esac; echo \$i; done; f() { local x=\$1; echo \"f:\$x\"; return 3; }; f a; echo rc=\$?; echo \$(( 0x10 + 010 ))'"
"\$b sh -c 'IFS=: read -r a b <<EOF
k:v:w
EOF
echo \"\$a|\$b\"; set -- x y z; shift; echo \$# \$1; echo \"\${1:-def}\" \"\${nope:-def}\"; x=abc; echo \${x:1:1}'"
"\$b sh -c 'trap \"echo bye\" EXIT; echo -e \"a\\\\tb\"; printf \"%s\\n\" \"\$((7/2))\"; [ -z \"\" ] && echo empty; test 3 -gt 2 && echo gt; echo \$(echo nested \$(echo deep))'"
"\$b sh -c 'x=\"a b  c\"; for w in \$x; do echo \"[\$w]\"; done; echo \"\$x\" | while read -r p q; do echo \"\$p/\$q\"; done; n=0; while [ \$n -lt 3 ]; do n=\$((n+1)); done; echo \$n'"
"\$b tar -cf t.tar -C zip one.txt two.txt; \$b tar -tf t.tar; \$b gzip -c names.txt | \$b gunzip -c | \$b md5sum; echo aGVsbG8= | \$b base64 -d; echo; echo hello | \$b base64"
"\$b xargs -n 2 < cut.txt | \$b head -3; echo 'a b' | \$b xargs -I{} echo '[{}]'; \$b uniq -c <<< \$'a\\na\\nb'; \$b tac names.txt | \$b head -1; \$b rev <<< abc"
"\$b diff names.txt names.txt; echo rc=\$?; \$b cmp names.txt sort.txt >/dev/null 2>&1; echo rc=\$?; \$b du -s roms | \$b awk '{print (\$1>0)}'; \$b df -m . | \$b awk 'NR==1{print \$1,\$2}'"
"\$b timeout 2 \$0 sleep 0.2; echo rc=\$?; \$b sleep 0.1; echo rc=\$?; \$b usleep 1000; echo rc=\$?; \$b nice -n 5 true; echo rc=\$?"
"\$b hexdump -C <<< AB | \$b head -1; \$b od -An -tx1 <<< AB; \$b dd if=names.txt bs=1 count=5 2>/dev/null; echo; \$b strings names.txt | \$b head -1"
"\$b env -i A=1 \$0 printenv A; \$b true; echo rc=\$?; \$b false; echo rc=\$?; \$b test -e nope; echo rc=\$?; \$b basename \"\$(\$b pwd)\" | \$b cut -c1"
)

mkdir -p /bb/out
: > /bb/out/diff.txt
same=0
differ=0
i=0
for c in "${cases[@]}"; do
	i=$((i + 1))
	fixture "/tmp/w/$i/o"
	o=$(cd "/tmp/w/$i/o" && b=old && eval "${c//\$0//tmp/oldbb}" 2>&1)
	ro=$?
	fixture "/tmp/w/$i/n"
	n=$(cd "/tmp/w/$i/n" && b=new && eval "${c//\$0//tmp/newbb}" 2>&1)
	rn=$?
	if [ "$o" == "$n" ] && [ "$ro" -eq "$rn" ]; then
		same=$((same + 1))
	else
		differ=$((differ + 1))
		{
			echo "=== case $i: $c"
			echo "--- old (rc=$ro)"
			echo "$o"
			echo "--- new (rc=$rn)"
			echo "$n"
		} >> /bb/out/diff.txt
	fi
done
echo "cases=$i same=$same differ=$differ"
