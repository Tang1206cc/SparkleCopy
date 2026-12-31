# Settings for dmgbuild 2.0.0. Keep the app and Applications link on either side of the arrow.
format = 'UDZO'
files = [defines['app']]
symlinks = {'Applications': '/Applications'}
icon_locations = {'SparkleCopy.app': (145, 112), 'Applications': (495, 112)}
window_rect = ((180, 180), (640, 240))
background = 'builtin-arrow'
icon_size = 106
text_size = 13
show_status_bar = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = 'icon-view'
