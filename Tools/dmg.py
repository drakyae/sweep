# The window you see when you open Sweep.dmg. Read by dmgbuild, see `make dmg`.
files = ["build/Sweep.app"]
symlinks = {"Applications": "/Applications"}
icon = "Resources/Sweep.icns"
background = "Resources/dmg.tiff"

format = "UDZO"
filesystem = "HFS+"

window_rect = ((240, 180), (640, 400))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

icon_size = 128
text_size = 13
icon_locations = {"Sweep.app": (170, 160), "Applications": (470, 160)}
