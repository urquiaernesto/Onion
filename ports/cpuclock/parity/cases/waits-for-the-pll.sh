# It polls the PLL until its "done" bit is set, and only then stores the
# LPF and reads the clock back.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
register 0x2BA 0xFFFE
timeout 30 cpuclock 600 > out &
sleep 3
echo "before done: $(cat out)"
registers | grep -E '^2a[02]=' || echo "LPF not stored"
register 0x2BA 1
status=0
wait $! || status=$?
echo "after done: $(cat out)"
echo "status $status"
registers
