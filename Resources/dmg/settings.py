# dmgbuild settings for the release DMG (see docs/releasing.md, "The DMG window").
# scripts/release.sh passes: -D app=<path to Context Window.app> -D background=<path to background.tiff>
import os.path

app = defines["app"]
app_name = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
hide_extensions = [app_name]

background = defines["background"]
# 400 points of content plus the title bar.
window_rect = ((200, 120), (640, 428))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
icon_size = 112
text_size = 13
arrange_by = None
icon_locations = {
    app_name: (170, 210),
    "Applications": (470, 210),
}
