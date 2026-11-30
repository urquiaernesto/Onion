# A failed write to stderr changes nothing either.
tree 2> /dev/full
echo "status $?"
tree nowhere 2> /dev/full
echo "status $?"
