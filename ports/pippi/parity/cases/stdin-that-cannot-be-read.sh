# A read that fails ends the input like its end does. A directory opens and
# cannot be read.
mkdir folder
pippi < folder
echo "status $?"
