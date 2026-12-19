# peony-qt (UKUI) 右键菜单插件
#
# 纯接口实现: 只需 Qt5 + peony-qt 头文件(已 vendor 到本目录 include/,
# 来源与刷新方法见 include/README.md), 不链接 libpeony(插件由 peony
# 进程经 QPluginLoader 实例化)。
#
# 硬失败纪律: -Dpeony-actions=true(默认) 时, Qt5 开发包/moc/头文件任一
# 缺失 → 立即 error() 使构建失败, 不再静默出"无插件包"(1.28.5-2kylin1
# 事故: 麒麟归档抖动 → 头文件拉取失败 → 插件被跳过 → UKUI 右键无菜单)。
# 确实要出无插件包, 显式 -Dpeony-actions=false。

cpp_found = add_languages('cpp', required: false)

if get_option('peony-actions')
  if not cpp_found
    error('peony-actions=true requires a C++ toolchain, none found')
  endif

  qt5core_dep    = dependency('Qt5Core', required: false)
  qt5gui_dep     = dependency('Qt5Gui', required: false)
  qt5widgets_dep = dependency('Qt5Widgets', required: false)
  if not (qt5core_dep.found() and qt5gui_dep.found() and qt5widgets_dep.found())
    error('peony-actions=true requires Qt5 development packages (Qt5Core/Qt5Gui/Qt5Widgets); ' +
          'to build without the plugin, pass -Dpeony-actions=false explicitly')
  endif

  # 头文件: 优先仓库内 vendored(peony/include/peony-qt/), 缺失时回退系统
  vendored_hdr = meson.current_source_dir() / 'include' / 'peony-qt' / 'menu-plugin-iface.h'
  have_vendored = run_command('test', '-f', vendored_hdr).returncode() == 0
  if have_vendored
    peony_inc = include_directories('include')
  else
    cxx = meson.get_compiler('cpp')
    if not cxx.has_header('peony-qt/menu-plugin-iface.h')
      error('peony-actions=true requires peony-qt headers: repo include/peony-qt/ missing ' +
            'and no system libpeony-dev found (see peony/include/README.md for refresh)')
    endif
    peony_inc = []
  endif

  # meson 0.63 的 qt5.preprocess 不支持 extra_args, 而 moc 不搜索编译器
  # 默认系统路径(解析 Q_INTERFACES 需要能找到 peony-qt/*.h),
  # 故手动跑 moc: include 路径 = Qt 头(pkg-config 推导) + vendored/系统 peony 头。
  # 另外插件不依赖 glib(Qt 的 signals 宏与 gdbusintrospection.h 成员冲突)。
  qt5_inc  = qt5core_dep.get_pkgconfig_variable('includedir')
  qt5_bins = qt5core_dep.get_pkgconfig_variable('host_bins', default: '')
  moc = find_program(qt5_bins / 'moc', 'moc', required: false)
  if not moc.found()
    error('peony-actions=true requires moc (from Qt5 dev package, e.g. qtbase5-dev-tools); ' +
          'to build without the plugin, pass -Dpeony-actions=false explicitly')
  endif

  # (meson 0.63 解析器不支持此处三目写法, 用普通 if/else)
  if have_vendored
    peony_inc_flag = ['-I' + meson.current_source_dir() / 'include']
    plugin_incdirs = [config_inc, peony_inc]
  else
    peony_inc_flag = []
    plugin_incdirs = [config_inc]
  endif

  # .qtmetadata 版本门禁(GFB-020): 宿主 peony 的 plugin-manager.cpp 做
  # MetaData.value("version") != VERSION → continue, 版本缺失/不符 = 插件被
  # 静默跳过(无日志、无菜单)。Qt 5.12 的 moc 不支持 Q_PLUGIN_METADATA 的 FILE
  # 参数(7kylin1 首试实证: 嵌入的 .qtmetadata 里没有版本串), 版本必须经
  # Q_CLASSINFO("version", ...) —— moc 把 Q_CLASSINFO 值序列化进 .qtmetadata
  # 的 "MetaData"(与官方 peony 插件同构)。
  # 三方同步校验(头文件字面量 ↔ bamboozip-plugin.json ↔ 本选项), 漂移即 setup
  # 失败。meson 0.63 无 json 模块, 借 python3 读 json/头文件; 无 python3 时仅
  # 告警 —— CI 构建容器恒有 python3, 且构建自检仍保证 .so 里确实嵌了版本串。
  peony_plugin_version = get_option('peony-plugin-version')
  py3 = find_program('python3', 'python', required: false)
  if py3.found()
    run_command(py3,
      '-c', 'import json, re, sys; jv = json.load(open(sys.argv[1]))["version"]; hdr = open(sys.argv[2]).read(); m = re.search(r"Q_CLASSINFO\(\"version\"\s*,\s*\"([^\"]+)\"\s*\)", hdr); (sys.exit("Q_CLASSINFO(\"version\") not found in peony-bamboozip-plugin.h") if m is None else None); hv = m.group(1); (sys.exit("header version " + hv + " != json version " + jv + ": keep in sync") if hv != jv else None); (sys.exit("header version " + hv + " != -Dpeony-plugin-version " + sys.argv[3] + ": keep in sync") if hv != sys.argv[3] else None)',
      meson.current_source_dir() / 'bamboozip-plugin.json',
      meson.current_source_dir() / 'peony-bamboozip-plugin.h',
      peony_plugin_version,
      check: true)
  else
    warning('python3 not found: cannot cross-check the peony plugin version ' +
            '(json/header/-Dpeony-plugin-version); the build selfcheck still gates the .so')
  endif

  moc_gen = custom_target('peony-plugin-moc',
    input: 'peony-bamboozip-plugin.h',
    output: 'moc_peony-bamboozip-plugin.cpp',
    command: [moc,
              '-I' + qt5_inc,
              '-I' + qt5_inc / 'QtCore',
              '-I' + qt5_inc / 'QtGui',
              '-I' + qt5_inc / 'QtWidgets',
              ] + peony_inc_flag + [
              '-I/usr/include',
              '@INPUT@', '-o', '@OUTPUT@'])

  shared_module('peony-menu-plugin-bamboozip',
    ['peony-bamboozip-plugin.cpp', moc_gen],
    dependencies: [qt5core_dep, qt5gui_dep, qt5widgets_dep],
    include_directories: plugin_incdirs,
    install: true,
    install_dir: join_paths(get_option('prefix'), get_option('libdir'),
                            'peony-extensions'),
  )
endif
