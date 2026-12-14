apps_icons = [
  ['16x16', 'bamboozip.png'],
  ['22x22', 'bamboozip.png'],
  ['24x24', 'bamboozip.png'],
  ['32x32', 'bamboozip.png'],
  ['48x48', 'bamboozip.png'],
  ['64x64', 'bamboozip.png'],
  ['128x128', 'bamboozip.png'],
  ['256x256', 'bamboozip.png'],
  ['512x512', 'bamboozip.png'],
]

actions_icons = [
  ['16x16', 'bamboozip-add-folder-to-archive.png', 'bamboozip-extract-archive.png', 'bamboozip-add-files-to-archive.png'],
  ['24x24', 'bamboozip-add-folder-to-archive.png', 'bamboozip-extract-archive.png', 'bamboozip-add-files-to-archive.png'],
]

foreach icon: actions_icons
  install_data(
    join_paths(icon[0], 'actions', icon[1]),
    install_dir: join_paths(get_option('prefix'), 'share/icons', 'hicolor', icon[0], 'actions')
  )
  install_data(
    join_paths(icon[0], 'actions', icon[2]),
    install_dir: join_paths(get_option('prefix'), 'share/icons', 'hicolor', icon[0], 'actions')
  )
  install_data(
    join_paths(icon[0], 'actions', icon[3]),
    install_dir: join_paths(get_option('prefix'), 'share/icons', 'hicolor', icon[0], 'actions')
  )
endforeach

foreach icon: apps_icons
  install_data(
    join_paths(icon[0], 'apps', icon[1]),
    install_dir: join_paths(get_option('prefix'), 'share/icons', 'hicolor', icon[0], 'apps')
  )
endforeach

install_subdir('scalable', install_dir : join_paths(datadir, 'icons', 'hicolor'))
