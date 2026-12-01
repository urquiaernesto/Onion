# --image: one image in the theme's frame, as the installer shows its
# firmware notice.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
launch "$data/images" "infoPanel -i page1.png"
pause 1.5
grab image
press Y
grab without-controls
press LEFT
grab after-left
quit A
