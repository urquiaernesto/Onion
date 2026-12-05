# -e and -i take the argument after them as their list, even one that looks
# like an option: here no option is missing its value.
mkdir -p opt/-i opt/kept
touch opt/-i/inside.txt opt/kept/name.-e opt/kept/name.txt
tree opt -e -i
echo "status $?"
tree opt -i -e
echo "status $?"
