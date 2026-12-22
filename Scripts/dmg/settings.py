# Looks of the disk image, read by dmgbuild.
import os

app = defines["app"]  # noqa: F821, dmgbuild provides it
here = defines["here"]  # noqa: F821

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents/Resources/AppIcon.icns")

background = os.path.join(here, "background.tiff")
window_rect = ((200, 200), (640, 400))
default_view = "icon-view"
icon_size = 112
text_size = 13
icon_locations = {os.path.basename(app): (170, 200), "Applications": (470, 200)}
