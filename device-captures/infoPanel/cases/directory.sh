# --directory: every image of a folder (the five pages of the test data of
# src/infoPanel, the C test's own), as the Gallery app browses screenshots.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
launch "$data/images" "infoPanel -d $data/images --show-theme-controls"
pause 1.5
grab image1
press RIGHT
grab image2
press A
grab image3
press Y
grab image3-without-controls
press Y
press LEFT
grab image2-again
press B
grab image1-again
press RIGHT
press RIGHT
press RIGHT
press RIGHT
grab image5
quit RIGHT
