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

# 不再安装上游遗留的 scalable/apps/bamboozip.svg(旧 engrampa 蓝色图标):
# 全部 9 个尺寸(16-512)均提供 BambooZIP 新图标 PNG, 去掉旧 SVG 避免
# UKUI/GTK/Qt 在开始菜单/任务栏/HiDPI 下优先命中旧蓝色图标。
