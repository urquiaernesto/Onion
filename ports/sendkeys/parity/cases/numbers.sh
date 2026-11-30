# The code and the value are read as the C library's `atoi` reads them:
# blanks, a sign, then digits up to the first byte that is none. What has no
# digits is 0, and nothing is refused.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys '  57' '+1' 057 01 57abc 1.9 0x39 0x1 abc def '' '' '- 5' '++1' "$(printf '\t\n57')" ' 2 3'
echo "status $?"
sent
