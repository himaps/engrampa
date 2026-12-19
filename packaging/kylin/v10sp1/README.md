# BambooZIP · 银河麒麟 V10 SP1 (arm64) 打包

面向银河麒麟桌面操作系统 V10 SP1（aarch64）的 BambooZIP 1.28.5（engrampa 衍生）构建与离线交付。
遵循项目沉淀的麒麟适配指南（focal 同源基线、离线闭包、只装缺失零升级）。

**与预装 engrampa 共存**（自 `1.28.5-3kylin1` 起，现役 `1.28.5-8kylin1`）：包名不同（`bamboozip`）且载荷
与其文件**零相交**（构建期 check-collisions 门禁 + deb 完整性门禁强制，CI verify-coexist 真装验证）——
安装无需备份回滚，双向卸载互不破坏。**注意：2kylin1 及更早版本不能用于已装
engrampa 的机器**（679 路径相交 dpkg 拒装 / 装后启动崩 / 无 peony 插件）。
**若曾用 `--force-overwrite` 装过 2kylin1**（engrampa 帮助/图标被 bamboozip 抢占归属），升级新版后
`dpkg -r/-i` 会删掉那 679 个文件——务必随后 `sudo apt-get install --reinstall engrampa engrampa-common`
还原，engrampa 即恢复完整可用（无源机器可用包内
`/usr/lib/bamboozip-offline/restore-engrampa.sh` 一键备份/还原，见 notes.md"残留机安全升级序"）。
压缩包文件的默认打开方式由你在系统"默认应用"里手动选择。

**版本要点**：
- `1.28.5-5kylin1` 起：右键菜单带「BambooZIP 设置…」项（`bamboozip --naming-settings`，
  可配命名模板/默认密码）；包内带 restore-engrampa 辅助脚本。
- `1.28.5-6kylin1` 起：启用 NLS（gettext），默认中文界面（zh_CN）。
- `1.28.5-7kylin1` 起：peony 右键插件 `.qtmetadata` 携带宿主版本 `3.2.2`
  （物理机 UKUI 右键菜单不出现的根因：版本缺失被 peony plugin-manager 静默跳过；
  Qt 5.12 moc 不写版本对，构建期以纯 Python ELF 过滤器克隆官方 3.2.2+1009 插件的
  16B 版本块进 `.qtmetadata`，配 setup 期交叉校验 + 官方样本逐字节形状门禁 +
  裸串自检/verify-kylin 断言 + postinst 告警）。
- `1.28.5-8kylin1` 起：全面替换 BambooZIP v2 新图标（`16/22/24/32/48/64/128/256/512`
  全 9 尺寸高清 Lanczos 缩放，透明底无小字糊边），并移除上游遗留的旧蓝色 engrampa
  矢量图 `scalable/apps/bamboozip.svg`（防止 UKUI/GTK 优先命中旧 SVG）。

## 产物

| 文件 | 内容 |
|---|---|
| `bamboozip_1.28.5-8kylin1_arm64.deb` | 主包。Depends 仅声明真实 ELF 依赖；Recommends 声明外部格式工具（p7zip-full、zip、unzip、unar、cpio…），在线机 `apt install` 时按需带入 |
| `bamboozip-offline_1.28.5-8kylin1_arm64.deb` | 离线套件 = 主包 + 依赖闭包 `debs/` + 只装缺失的安装脚本（4kylin1 起非交互自动继续升级）+ `manifest.txt`（sha256 清单） |

基线：`ubuntu:20.04`（focal）容器构建 —— 与麒麟 V10 SP1 同源（glibc 2.31 / GCC 9.3 / 包名一致），
产物在目标机无任何系统组件升级需求。构建后自动做 glibc 符号门禁（≤ 2.31）与载荷自检。

## 构建可行性评估（目标机 glibc 2.31）

glibc 符号版本在**链接期**由构建机 libc 固化进二进制，运行时由宿主提供，向下不兼容。
本方案对 glibc 2.31 目标可行，依据三层：

1. **链接期封顶**：构建容器 `ubuntu:20.04` 自身就是 glibc 2.31 —— 产物 GLIBC 需求
   必然 ≤ 2.31（硬天花板），CI 另有 `objdump -T` 扫描门禁独立断言；
2. **API 水位**：engrampa 1.28.5 上游声明的最低库版本（glib ≥2.50 / gtk ≥3.22 /
   json-glib ≥0.14）远低于 focal 提供的 2.64 / 3.24 / 1.4.4，麒麟 V10 SP1 与 focal
   同源同版本，源码层面不存在更高 API 需求；
3. **旧配置自动迁移**：首次启动时把旧 engrampa schema 里已配置的命名模板/预设密码
   拷贝到新 schema（仅在新值仍为默认时），无需重新配置。

配套约束：**Depends 版本下限只写在有真实意义的少数包上**（`libc6 (>= 2.31)` 与上游
声明的最低项），其余不带版本——若拿构建机版本当下限（如 focal 的
`libgcc-s1 (>= 10.5.0)`），麒麟若随 GCC 9.x 家族的 libgcc-s1，dpkg 会因依赖不满足
拒绝 configure，而纯 C 的 BambooZIP 实际只用 GCC_3.0 级古老符号。

## CI

`.github/workflows/packaging-kylin-v10sp1.yml`（公开仓库，`ubuntu-24.04-arm` 原生 arm64 runner 免费可用）：

1. **build** — `ubuntu:20.04` 容器：
   主包构建 → 离线闭包下载（Essential/系统核心黑名单剔除）→ 双 deb 载荷自检 → glibc 门禁。
2. **verify** — 干净 focal 容器模拟目标机：`dpkg -i` 离线包 → 跑安装脚本 →
   断言 `bamboozip --version`、ldd 零 `not found`、required 工具齐备、
   **零升级断言**（装前装后 dpkg 快照比对：任何已装包版本变化/移除即失败）。
3. **verify-kylin** — 真实麒麟包环境容器 `ghcr.io/distrotwin/kylin:v10sp1-base-arm64-20260903`
   （麒麟公开 apt 归档自举，钉带日期 tag），同一套验证脚本再过一遍——
   验证"闭包包名/版本在真实麒麟上成立"（指南第 5 节要求）。
   > 极简验证容器比真实麒麟桌面更瘦（缺 `libdbus-1-3`/`libselinux1` 这类桌面必装、
   > 但按指南进闭包黑名单的库）。构建时另发 `dist/verify-baseline*/` 夹具
   > （不在离线包内），verify 跑安装前先装夹具模拟桌面基线。
4. **release** — 推 `v*` tag 时上传双 deb + SHA256SUMS。

若将来仓库转私有（无 arm64 runner）：把 `runs-on` 换成 `ubuntu-latest`，在 job 里加
`docker run --platform linux/arm64`（QEMU binfmt）执行同样脚本，速度慢一个量级。

## 目标机安装

### 在线机

```bash
sudo apt install ./bamboozip_1.28.5-8kylin1_arm64.deb
# Recommends 里的 p7zip-full/zip/unzip/unar/cpio 由 apt 自动拉齐
```

### 离线机

```bash
sudo dpkg -i bamboozip-offline_1.28.5-8kylin1_arm64.deb
# postinst 经 systemd-run 延迟 10 秒自动执行安装脚本(锁释放后);
# 无 systemd 环境按提示手动执行:
sudo /usr/lib/bamboozip-offline/install-offline.sh
# 4kylin1 起: 已装旧版 bamboozip 时, 非交互也自动继续升级(日志醒目提示), 无需
# 手动加 BAMBOOZIP_OFFLINE_YES=1; 要保留旧硬中止可设 BAMBOOZIP_OFFLINE_STRICT=1。
# 若该机曾用 --force-overwrite 装过 2kylin1: 装完后补
#   sudo apt-get install --reinstall engrampa engrampa-common
# 以还原被升级删掉的 engrampa 帮助/图标(详见 notes.md 残留机安全升级序)。
```

安装脚本铁律（对应指南红线）：

- 依赖闭包**只装目标机缺失的包**（`dpkg-query` 状态非 `install ok installed` 才装），
  没有任何版本比较分支，**绝不升级/替换已装系统组件**；
- BambooZIP 与预装 engrampa 不同包名，dpkg 层面共存，互不覆盖；
- 闭包构建期已剔除 Essential=yes 与黑名单（glibc、`systemd*`、`dbus*`、`libpam*`、
  `udev`、`login`、`passwd`，以及 **GCC 运行时家族**）——后者因
  `libgcc-s1/libstdc++6/libobjc4` 与 `gcc-10-base` 之间互相"严格等于"钉版本
  （麒麟的 gcc-10-base 是 `10.3.0-1kylin1~20.04`，focal 的任何一份都钉不上），
  跨源携带必然 configure 失败，只能视为系统基件交给目标机自带；
- **libobjc4 例外**（unar/gnustep 链需要、非普装）：从麒麟自家归档
  `archive.kylinos.cn/kylin/KYLIN-ALL/`（suite `10.1`，main/arm64）拉取，随包放在
  `debs-kylin/`，安装时与 objc 家族构成"目标敏感批"单独装——在非麒麟版本环境
  失败时降级为醒目告警（unar/RAR 在该机不可用），不影响其余功能；
- 装完 ldd 复验 + `bamboozip --version` + 核心工具检查（7z/zip/unzip/cpio 致命，
  unar/lsar 因上述原因为警告），全部就绪或仍缺清单都会明确报告，
  日志在 `/var/log/bamboozip-offline-install.log`。

## 默认应用（手动切换）

安装不改变系统默认压缩程序。装完后在系统"默认应用"设置里，把压缩包类型的
默认打开方式从"归档管理器（engrampa）"切换为"Archive Manager（BambooZIP）"即可；
也可批量执行（示例）：

```bash
xdg-mime default bamboozip.desktop application/zip
```

## 外部工具清单

`external-tools.list` 定义 BambooZIP 以**子进程方式**调用的格式后端（ldd 闭包带不上，
必须显式列清单）。`required` 五件套：`p7zip-full`、`zip`、`unzip`、`unar`、`cpio`；
其余为 optional（ar/isoinfo/rpm2cpio/xz/zstd/bzip2/lha/arj/arc/ace/alz/lrz/lzo…），
focal 归档缺哪个就告警跳过。RAR/RAR5 由 `unar` 支撑（focal 无非自由 rar 包）。
增删工具只改这一个文件，Recommends 与离线闭包同时生效。

## 构建细节备忘

- **mate-submodules**：仓库内 submodule 检出（54fff1b，2020）无 `meson.build`，
  meson 的 wrap 文件又指向未固定的 master。构建脚本钉住已知含 `meson.build` 的提交
  `4074560`（2023-08-30）克隆到 `subprojects/`，可复现且不随上游漂移。
- **meson 0.63.3**（pip）：focal apt 的 meson 0.53 与 1.28.5 的构建脚本有兼容风险。
- **`-Dcaja-actions=true`**：构建 caja 右键扩展（麒麟主源带 caja/libcaja-extension1）。
- **`-Dpackagekit=false`**：麒麟走自己的软件商店体系。
- **Depends 版本下限克制策略**：仅 `libc6 (>= 2.31)` 与上游声明的最低项带版本，
  其余裸包名 —— 避免构建机版本（focal 后缀/GCC 世代）与麒麟实机差异导致 dpkg 拒绝
  configure，详见上文"构建可行性评估"。
- `ubuntu:20.04` 镜像随 ESM 冻结基本不变，但发布重要版本时仍建议在 release notes
  记录构建所用镜像 digest。

## 功能基线

- ✅ 打开压缩包后选中文件**拖拽到桌面/文件夹**（XDS 协议）；
- ✅ **双击打开**包内文件（解压到临时目录 + 默认程序 + 修改回写询问）；
- ✅ 大小列**自动单位**显示；
- ✅ **压缩密码**：手动输入（原有）+ **预设密码**（WinRAR 式）；
- ✅ **BandiZip 式命名模板**；
- ✅ **caja + peony(UKUI) 右键一步到位**（压缩为<模板展开名>/加密压缩）；
- ✅ **可视化命名设置**（⚙ 按钮：模板+密码+实时预览）。

## 命名模板与预设密码

**可视化配置**：批量压缩对话框中名称输入框旁有"命名设置"图标按钮（⚙），
打开即可编辑模板与预设密码，模板输入时下方**实时预览**展开效果；
等价的命令行配置（脚本/批量部署用）：

```bash
# 命名模板: ${NAME}=基名(单文件去源扩展名/多选取父目录名),
# 其余按 strftime 展开。示例即 BandiZip 同款:
gsettings set org.mate.bamboozip.dialogs.batch-add naming-template \
    '${NAME}【%Y_%m_%d_%H_%M_%S】.zip'

# 预设密码: "压缩为加密压缩文件"一步到位项与对话框预填共用
gsettings set org.mate.bamboozip.dialogs.batch-add default-password '你的密码'
```

模板行为（与 BandiZip 对齐）：

- 对话框（任意文件管理器的"压缩"入口）：默认文件名按模板展开；
  模板自带已知扩展名时格式下拉自动跟随，确认时不会重复追加扩展名；
- 右键菜单一步到位两项，**caja 与 peony(UKUI 默认文件管理器)都支持**：
  - **压缩为 <模板展开名>**——不弹对话框，一步到位创建；
  - **压缩为加密压缩文件**——使用预设密码一步到位（未配置预设密码或
    目标已存在时自动回退到对话框由用户确认）；
  - 实现形态：caja 走 `libcaja-bamboozip.so` 扩展；peony 走 Qt5 插件
    `libpeony-menu-plugin-bamboozip.so`（`/usr/lib/<arch>/peony-extensions/`，
    构建时从麒麟归档的 libpeony-dev 取头文件编译，纯接口实现不链接 libpeony）；
- 对应 CLI：`bamboozip --instant-add [--encrypt] <文件...>`（自定义集成用）。
