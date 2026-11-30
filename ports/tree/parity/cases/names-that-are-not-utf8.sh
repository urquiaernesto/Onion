# Names are bytes: they are printed and ordered as they are.
dir=$(printf 'r\351sum\351')
mkdir -p "$dir/$(printf 'd\351j\340')"
touch "$dir/$(printf 'caf\351.txt')" "$dir/$(printf '\377\376')" "$dir/plain.txt" \
	"$dir/$(printf 'd\351j\340')/$(printf '\200.txt')"
tree "$dir" -i txt
