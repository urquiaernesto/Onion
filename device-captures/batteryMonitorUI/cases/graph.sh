# The battery graph over the device's own battery log, at each zoom and
# scrolled back. Written from src/batteryMonitorUI/batteryMonitorUI.c:
# LEFT goes back in time and RIGHT forward, R1/R2 zoom in and L1/L2 out
# (three levels), B exits. The graph is drawn against the time of day, which
# input/state.txt records. batmon keeps logging meanwhile: its rows of these
# minutes go to the copy and are lost, the device's own log is untouched.
program batteryMonitorUI
requires file /mnt/SDCARD/Saves/Common/battery_logs/battery_logs.sqlite
screen_inputs
protect /mnt/SDCARD/Saves/Common/battery_logs
record /tmp/deviceSN
launch_app BatteryMonitorUI
pause 0.3
grab computing
pause 3
grab graph
press LEFT
grab back1
press LEFT
grab back2
press RIGHT
grab back1-again
press R1
grab zoom1
press R1
grab zoom2
press R2
grab zoom2-at-the-end
press LEFT
grab zoom2-back1
press L1
grab zoom1-out
press L2
grab zoom0
press L1
grab zoom0-at-the-end
quit B
