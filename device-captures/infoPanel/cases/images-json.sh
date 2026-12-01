# --images-json: the images and titles a JSON file lists, as the Quick Guide
# shows its pages. Going back from the first ends it, as cancelled.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
launch "$data/images" "infoPanel --images-json images.json"
pause 1.5
grab page1
press RIGHT
grab page2
press RIGHT
grab page3
press LEFT
grab page2-again
press LEFT
quit LEFT
