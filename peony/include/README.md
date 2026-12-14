# Vendored peony-qt headers —— 来源记录

本目录头文件取自银河麒麟 10.1 官方归档的 `libpeony-dev` deb,
供 peony-qt(UKUI)右键菜单插件编译(纯接口实现,不链接 libpeony):

- 包:       libpeony-dev_3.2.2+1009_arm64.deb
- 来源:     http://archive.kylinos.cn/kylin/KYLIN-ALL/pool/main/p/peony/libpeony-dev_3.2.2+1009_arm64.deb
- deb sha256: 7e4c6f82f7df824ba473be4d16c2c40964b5ec4e8748877018fb00733cd3ed48
- 取用日期:  2026-12-14
- 许可证:    LGPL-3.0+(KylinSoft Co., Ltd., 见各文件头)
- 目标机:    银河麒麟 V10 SP1 desktop aarch64,peony 3.2.2+1009

只取插件接口的最小包含闭包(3 个文件,其余 133 个头文件不需要):
  menu-plugin-iface.h   右键菜单插件接口(MenuPluginInterface, IID 定义)
  plugin-iface.h        插件基接口(PluginInterface)
  peony-core_global.h   导出宏(qglobal 包装)

刷新方法:重新拉取归档 deb(核对包名/版本未变),覆盖本目录并更新
上面 sha256 与日期。peony 大版本升级后必须重新取头文件并回归
(IID/接口与 peony 版本强相关)。
