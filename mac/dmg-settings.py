# dmgbuild settings: a fixed window with the app on the left, an Applications shortcut on the right,
# and a background picture that says "drag it over" (mac/dmg-bg.tiff holds 1x + Retina).
import os
app = defines.get("app", "dist/Crewers.app")  # noqa: F821 (dmgbuild passes `defines`)
format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}
background = os.path.join(os.path.dirname(os.path.abspath(app)), "..", "mac", "dmg-bg.tiff")
window_rect = ((200, 140), (660, 400))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 112
text_size = 13
icon_locations = {os.path.basename(app): (165, 210), "Applications": (495, 210)}
