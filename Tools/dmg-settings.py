# Window layout for dmgbuild, used by Tools/make-dmg.sh
app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines["icon"]
background = defines["background"]
format = "UDZO"
filesystem = "HFS+"
window_rect = ((200, 200), (600, 400))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 128
text_size = 13
icon_locations = {"TameCPU.app": (160, 190), "Applications": (440, 190)}
