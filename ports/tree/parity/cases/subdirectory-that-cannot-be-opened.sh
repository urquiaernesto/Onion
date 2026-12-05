# A directory nested deeper than a path may be long is listed, cannot be
# opened and is counted neither as a directory nor as a file.
top=$PWD
name=$(printf 'd%.0s' $(seq 1 250))
mkdir deep && cd deep || exit 99
for level in $(seq 1 18); do
	mkdir "$name" && cd "$name" || exit 99
done 2> /dev/null
touch bottom.txt
cd "$top" || exit 99
tree deep
