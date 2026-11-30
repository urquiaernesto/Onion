# More output than one buffer of stdout holds.
mkdir big
(cd big && touch $(seq -f 'file-%03g.dat' 1 400))
tree big
