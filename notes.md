# BambooZIP 开发笔记（notes.md）

> 本文件记录 BambooZIP（engrampa 衍生，面向银河麒麟 V10 SP1 arm64）的全部变更、
> 注意事项、关键技术与踩坑指北。配合 `packaging/kylin/v10sp1/README.md`（交付/安装/CI）阅读。

---

## 一、变更记录（按时间序）

### 1. 基础适配（2026-10，~22 轮 CI 迭代至全绿）
- 以 engrampa 1.28.5 为基线，面向银河麒麟 V10 SP1（aarch64）做 deb 打包：
  - 双 deb 件套：`bamboozip_<ver>_arm64.deb`（主包）+ `bamboozip-offline_<ver>_arm64.deb`（离线套件：主包+依赖闭包+只装缺失的安装脚本）；
  - focal（ubuntu:20.04）同源基线构建，glibc 2.31 封顶，CI 有 `objdump -T` 符号门禁独立断言；
  - 依赖闭包 BFS 展开 + Essential/系统核心黑名单剔除（glibc/systemd/dbus/PAM/udev/login/passwd/GCC 运行时家族）；
  - CI 三道门禁：build（focal arm64）→ verify（干净 focal 容器）→ verify-kylin（distrotwin 真实麒麟包环境容器 `v10sp1-base-arm64-20260903`），含 ldd 零 not found、`bamboozip --version`、外部工具、零升级断言。

### 2. 功能增强一期（2026-10-25）
- **BandiZip 式命名模板**：`src/naming-template.c`（先 strftime 后 `${NAME}`，顺序保护文件名中的 `%`）；
  `${NAME}` = 单文件去扩展名基名 / 多选取父目录名；对话框默认名随模板展开；
  模板自带已知扩展名时格式下拉预选且确认时不重复追加。
- **WinRAR 式预设密码**：对话框预填 + "压缩为加密压缩文件"一步到位项共用。
- **一步到位压缩 CLI**：`bamboozip --instant-add [--encrypt] <文件...>`，
  经 window object-data 标志传入 `dlg_batch_add_files` 入口拦截；无预设密码或目标已存在时回退对话框。
- **caja 右键扩展**：菜单实时预览模板展开名（扩展内联了一份模板展开实现，独立编译不便链接主程序）。
- **可视化命名设置**：批量压缩对话框名称框旁 ⚙ 按钮 → 模板+密码+实时预览对话框。

### 3. 功能增强二期（2026-10-27/28）
- **peony-qt(UKUI) 右键插件**：麒麟 V10 SP1 的 peony 3.2.2 是 Qt 系（`MenuPluginInterface`），
  Qt5 插件装 `/usr/lib/<arch>/peony-extensions/`；纯接口实现不链接 libpeony，
  头文件由构建脚本从麒麟 10.1 归档的 `libpeony-dev` deb 解包到容器 `/usr/include`。
- 与 caja 侧同款两个一步到位菜单项；gsettings 读取经 QProcess 调 CLI（原因见踩坑 #9）。

### 4. 官方仓库合并 + 改名 BambooZIP（2026-12-03）
- 合并 `mate-desktop/engrampa` master（领先 8 提交：窗口双销毁修复 + 7 个 Weblate 翻译），零冲突。
- **改名 engrampa → BambooZIP**（包名 `bamboozip`），动机：与麒麟预装的 engrampa 包**命名冲突导致无法安装**。
  改名后 dpkg 层面共存，互不覆盖，无需 dpkg-repack 回滚：
  - 二进制/路径：`/usr/bin/bamboozip`、`share/bamboozip/`、`libexec/bamboozip/`、man `bamboozip.1`；
  - 桌面集成：`bamboozip.desktop`（Name=BambooZIP Archive Manager, Icon=bamboozip）、
    `org.mate.BambooZIP.service`、appdata；MimeType 声明与 engrampa 相同，
    默认打开方式由用户在系统"默认应用"手动切换（用户选择，postinst 不自动接管）；
  - GSettings：`org.mate.engrampa.*` → `org.mate.bamboozip.*`（id+path 全改；**`ENGRAMPA_*` C 宏名保留**，只改值）；
  - caja 扩展：模块 `libcaja-bamboozip.so`、菜单 id `CajaFr::` → `BambooZip::`、CLI 调用名改 `bamboozip`；
  - peony 插件：`libpeony-menu-plugin-bamboozip.so`、类名 `PeonyBamboozipPlugin`、QProcess 调用/schema/图标名同步；
  - 图标：用户设计稿（国家保护动物系列）9 个 hicolor 尺寸（16/22/24/32 由 512 Lanczos 缩放，64-512 用原文件）；
  - 旧配置迁移：首次启动把旧 engrampa schema 的命名模板/预设密码拷贝到新 schema
    （仅新值仍为默认时；`preferences.c:bamboozip_migrate_legacy_settings`，`initialize_data` 调用）；
  - 改动范围刻意不动：`ENGRAMPA_*` 宏名、`fr-*.c` 源文件名、help/ yelp 文档、autotools 遗留
    （Makefile.am/configure.ac/.travis.yml——meson/CI 构建路径不使用）。

### 5. 发布 Release v1.28.5-bamboozip1（2026-12-03/04）
- tag 推 `v1.28.5-bamboozip1` 触发全流程 + release job 原生发布（双 deb + SHA256SUMS 公开直链）。
- 首发 run 失败根因：release job 无 checkout 步骤，`gh release create` 报
  `fatal: not a git repository`——修复为 step 显式 `GH_REPO: ${{ github.repository }}`；
  同时补齐 verify-kylin 的 `BAMBOOZIP_SKIP_XVFB` 改名漏网。
- 修复推 master 后**删 tag 重打**到含修复的 HEAD（GitHub 重跑永远用 tag 指向 commit 的旧
  workflow 文件，旧 tag 上重跑必再挂）→ run 47127223577 四 job 全绿，Release 上线：
  https://github.com/himaps/engrampa/releases/tag/v1.28.5-bamboozip1

### 6. 离线包开机安全实证（2026-12-04，针对"装离线包会不会崩系统"的审查）
- 解析官方 `bamboozip-offline` deb：175 闭包 + 2 麒麟 + 1 主包；按启动路径敏感模式
  （systemd/udev/dbus/PAM/glibc/GCC 运行时/initramfs/kernel/grub/plymouth/NetworkManager）
  逐一匹配——**零命中**，闭包全为用户态（GUI 库/格式工具/字体/dconf/tzdata）。
- 四层防线：① 构建期黑名单剔除敏感件；② 安装只装缺失、无升级分支（麒麟预装件全跳过）；
  ③ 无 `--force-overwrite`，文件冲突/依赖不满足即报错中止；④ 失败方向安全——最坏情况
  是部分用户态库"未配置"（`dpkg --audit` 可见、`dpkg --configure -a` 可恢复），
  不在任何启动路径上。
- 结论：不会导致系统崩溃/进不了系统。残余风险只有两条且不指向崩溃：
  真机 KYSEC 严格模式可能拦未签名二进制（程序拒绝执行，按麒麟文档处理）；
  厂商 respin 包版本差异致个别闭包依赖不满足（脚本安全中止）。

### 7. 真机 Conflicts 事故与修复（2026-12-11，版本 1.28.5-2kylin1）
- 真机装离线包失败：闭包内的 focal `adwaita-icon-theme-full` 控制字段
  `Conflicts: adwaita-icon-theme(<<focal版)`，要求反配置麒麟预装的
  `adwaita-icon-theme 3.36.0-1kylin1` → dpkg 拒绝，主批中止，应用本体未装到。
  CI 双容器（focal 干净 + distrotwin 无桌面）都没有麒麟图标主题包，测不出这一类。
- 双修复：
  1. 构建期黑名单剔除 `adwaita-icon-theme-full`（装饰性 Recommends 图标全集，
     麒麟自带 adwaita 主题足够）；
  2. 安装脚本通用**冲突预检**：任一闭包 deb 的 Conflicts/Replaces 目标若
     "已装在本机且不在本批内" → 跳过该包并醒目告警（绝不 force，
     若影响运行库由 ldd 门禁大声报错）；
- 版本 bump `1.28.5-1kylin1` → `1.28.5-2kylin1`；顺带补齐 make-offline 残留的
  `ENGRAMPA_PKG_VERSION` 环境变量（改名漏网）。

### 8. 真机"装不上/装完崩/无右键"三连事故与 3kylin1 全修（2026-12-14）
物理机装 `1.28.5-2kylin1` 暴露三类 CI 盲区（外部分析文档 `design/` 提出，
逐条对照已发布 deb 与源码核实后实施，dbb76b8）：

1. **dpkg 拒装（679 路径相交）**：help 目录（96 语言 `share/help/<lang>/engrampa/`，
   来自 `gnome.yelp('engrampa')` 目标名）+ 7 个图标（6 动作图标 + `scalable/apps/engrampa.svg`）
   仍按 engrampa 命名安装，与预装 `engrampa-common` 同路径 → "trying to overwrite"。
   修复：yelp 目标名改 `bamboozip`、图标加 `bamboozip-` 前缀（含 14 处 .ui 引用）、
   help URI / about logo / DocPath 同步；**不加** Conflicts/Replaces、**不用** --force。
2. **装完启动即崩**：迁移函数读 `org.mate.engrampa.dialogs.batch-add` 的
   `naming-template` 键——预装 engrampa 1.24.0 的该 schema 只有 3 个键，
   `g_settings_get_string` 对不存在的键走 GLib `g_error`（abort 不可捕获）。
   且旧 schema 在真实世界从未有过这两个键，迁移永远空转 → **直接删除**
   （fr-init/preferences 三处）。
3. **UKUI 右键无菜单（P0 功能缺失）**：peony 插件在每次发布里静默漏装——
   `prepare_peony_headers` 依赖麒麟归档（间歇抖动），三条静默 `return 0` 跳过 +
   载荷自检只打 WARNING。修复：3 个 peony-qt 头文件 vendor 进仓库
   （`peony/include/`，LGPL-3，来源+sha256 见其 README），meson 缺件即 `error()`，
   构建脚本联网兜底失败即 die，载荷自检缺插件即 die；verify-kylin 加插件安装断言。

防回归门禁（此前"CI 全绿但包不可用"的机制性修复）：
- **载荷冲突门禁**：`packaging/kylin/v10sp1/check-collisions.sh` 对
  engrampa 1.24.0 + engrampa-common 1.24.0 基线清单求交（refs/ 入库，
  `././` 双前缀归一化修正——只剥一层会假绿），build job 出包即跑；
- **verify-coexist job**（新增）：focal 容器预装 `engrampa=1.24.0-2` 后
  零 force 装 bamboozip：engrampa 文件零丢失、路径零相交、双双 xvfb 存活
  （8s 存活 = timeout 124 + 日志无 GLib-GIO-ERROR）、schema 各自独立、
  反向卸载后 engrampa 完好；
- **死 D-Bus service 删除**（`bamboozip-server` 不存在）。

版本 bump `1.28.5-2kylin1` → `1.28.5-3kylin1`，tag `v1.28.5-bamboozip3`。
注意：2kylin1 及以前的包**不能**用于已装 engrampa 的机器（会拒装/装后崩），
旧 release 已标注 superseded。

---

## 二、注意事项（当前状态与约束）

1. **目标环境**：银河麒麟 V10 SP1 desktop aarch64（glibc 2.31 / GCC 9.3 / Ubuntu 20.04 同源包）。
   构建容器 `ubuntu:20.04`，CI 在 `ubuntu-24.04-arm` 原生 runner（公开仓库免费）。
2. **共存语义**：BambooZIP 与预装 engrampa 可同机安装；压缩包默认打开方式手动切换
   （系统设置或 `xdg-mime default bamboozip.desktop application/zip`）。不要做 postinst 自动接管。
3. **运行时依赖**：主程序 Depends 仅声明 ELF 依赖（由 objdump/ldconfig/dpkg -S 自动生成，
   版本下限只写 libc6/glib/gtk/json-glib 四项）；外部格式后端走 Recommends（在线按需）或离线闭包
   （external-tools.list 单点配置，required=p7zip-full/zip/unzip/unar/cpio）。
4. **Qt5 说明**：peony 插件的 Qt5 运行库由宿主 peony 进程环境提供（UKUI 桌面必有），
   不进 deb Depends；无 peony 的机器上插件文件闲置无害。
5. **密码明文警示**：预设密码存 dconf（明文）。合规场景建议改 libsecret。
6. **上游同步**：`git fetch upstream`（mate-desktop/engrampa，SSH 远端已配）后合并；
   我们只在 `src/`(功能)/`caja/`/`peony/`/`data/`(品牌化)/`po/zh_CN` 有分叉，翻译类提交基本零冲突。
7. **验证容器边界**：distrotwin 镜像 = 麒麟公开归档的包环境，非完整安装介质
   （无内核态/KYSEC LSM 行为）；包级兼容结论可信，整机行为需真机抽验。
8. **网络**：github.com:443 间歇断连（重试+SSH 优先）；麒麟归档 archive.kylinos.cn 对 Azure runner
   间歇抖动（所有索引/deb 下载都带 --retry，deb 下载用失败清单多轮重试）。
9. **主包/离线包体积差是设计使然**（1.1 MB vs 53 MB）：主包只含应用本体，依赖走 apt
   在线拉齐；离线包 = 主包 + 176 个闭包 deb（53 MB ≈ 其总和，内层已是 xz 无法再省），
   供无软件源的国产化离线机。不要合并成单一大包，也不要让在线机白下 52 MB。
10. **发布链路**：推 `v*` tag → 全流程在 tag 代码上重跑 → 全绿后 release job 原生发布
    （GH_REPO 显式指定）。tag 重跑永远用 tag 指向 commit 的旧 workflow 文件——改 workflow 后
    必须删 tag 重打（见踩坑 #20/#21）。Release 资产为公开直链（永久、免登录），
    Actions artifacts 需登录且 14 天过期（仅供 CI 内部交接）。

---

## 三、关键技术（怎么做对的）

1. **focal 同源基线**：glibc 符号在链接期固化，构建容器 libc=2.31 ⇒ 产物需求必然 ≤2.31（硬天花板），
   CI `objdump -T` 门禁独立兜底；Depends 版本下限只写有真实意义的四项（避免 focal 后缀 vs kylin
   后缀 dpkg 比较互卡）。
2. **依赖闭包 BFS（黑名单感知）**：不能用 `apt-cache depends --recurse` 一把梭——它不认识黑名单，
   会把 systemd 整棵子树（ntpsec→python3-ntp…）拖进包里；逐节点 BFS，黑名单/虚拟包节点不入闭包不展开。
3. **dpkg -i 离线安装两阶段**：`dpkg -i` 按档案字母序处理，解包期 Pre-Depends 时序
   （gawk 先于 libmpfr6）两遍 dpkg -i 解决；**配置期顺序**（dconf-gsettings-backend 先于
   dconf-service）必须 `dpkg --configure -a` 拓扑配置；成败判定用"清单内包全部
   `install ok installed`"，不看 dpkg 退出码。
4. **ELF→包名解析**：objdump -p NEEDED → `ldconfig -p` 得路径 → `dpkg -S` 查属主；
   **usr-merge 双路径都要试**（多数包 dpkg 库记 /usr/lib，glibc 记老 /lib 路径）；
   再过滤 -dev/-doc/-dbg 防止 dev 包抢先命中。
5. **跨发行版钉版本雷区**：GCC 运行时家族（libgcc-s1/libstdc++6/libobjc4）与 gcc-10-base
   互相"严格等于"钉版本——麒麟 gcc-10-base=10.3.0-1kylin1~20.04，focal 任何一份都钉不上。
   这些包视为系统基件进黑名单；非普装的 libobjc4/libgc1c2 从麒麟归档解析闭包随包带（debs-kylin/）。
6. **peony-qt 插件构建**：moc 不走编译器默认系统路径 → custom_target 手动跑 moc
   （Qt include 从 Qt5Core pkg-config includedir 推导、moc 从 host_bins 定位、补 -I/usr/include）；
   meson 0.63 的 qt5.preprocess 参数名是 moc_headers 且无 extra_args。
7. **麒麟归档结构**：updates 套件（10.1-2403/2203-updates）索引是**增量索引**（只含有更新的包）；
   系统/安全栈（libpam/libapparmor/libkysec/policycoreutils）在 **universe** 组件；
   夹具/闭包解析必须 base+universe 合并，且**夹具版本要镜像容器现状**（容器 dbus 栈停在
   10.1 基础版 2kylin2.1，取 2403 最新反而钉不上）。
8. **图标生成**：用户 512 设计稿 → Pillow Lanczos 缩 16/22/24/32/48，64-512 用原文件；
   hicolor 9 目录齐装。
9. **CI 监控**：匿名 GitHub API 从共享 NAT 出口 60 次/时限常年打满 → 用
   `git credential fill` 取推送凭证做 Bearer 认证（5000/时限）；job 结束才有日志，
   失败日志尾部回显到控制台是排障关键。

---

## 四、踩坑指北（每条都是 CI 实证）

### 构建期
1. **meson 参数序**：focal python3.8 的 argparse 对 `meson setup BD --opts SD`（选项后跟
   sourcedir 位置参数）报 unrecognized arguments——规范写法 `cd 源码目录 && meson setup <builddir> --opts`。
2. **dpkg 控制字段**：多包必须逗号分隔；空格分隔报 syntax error。
3. **git add 覆盖面**：改名时根目录的 `meson.build` 曾漏 add（只加了子目录），
   子目录用新变量、父文件定义旧名 → `Unknown variable`（改名类大变更要 `git status` 全量核对）。
4. **载荷自检模式**：`$path` 自带前导 `/`，模式写成 `"/$path$"` 拼出 `//usr/...` 永不匹配；
   `dpkg-deb -c` 路径带 `./` 前缀，按后缀+行尾锚定。
5. **SIGPIPE 红线**：`grep -q` 于管道、awk `exit`、`head -1` 都可能提前退出杀掉生产端
   （30MB 索引解压流实证 141 退出）——全量读取（`sed -n 1p`、awk 标志复位）。
6. **子壳状态语义**：ok=1 当成功 → set -e 在子壳语句处直接杀脚本，下一行 `|| die` 救不了
   独立语句——表现为无报错静默死亡；子壳退出码必须 0=成功。
7. **$( ) 里函数的诊断**：stdout 全被吞进变量，诊断必须 `>&2`。
8. **`git add` 路径面**：CI 路径过滤与 add 范围要覆盖新增目录（peony/** 曾漏配不触发）。
9. **系统锁**：dpkg 全程持锁，postinst 嵌套 dpkg -i 用 `systemd-run --on-active=10` 延迟。

### 运行/安装期
10. **Pre-Depends 字母序**：批内 gawk 排在 libmpfr6 前，dpkg 解包拒装——两遍 dpkg -i。
11. **配置期拓扑**：dpkg -i 不按依赖序 configure——`dpkg --configure -a` 收尾 + 逐包验 ii 状态。
12. **docker path-exclude**：ubuntu 镜像裁掉 /usr/share/man → gawk postinst 的
    update-alternatives --slave man 页失败；验证容器先 `sed -i '/^path-exclude/d' /etc/dpkg/dpkg.cfg*`。
13. **极简容器缺口**：distrotwin kylin base 没装 bash（lrzip 依赖）；ubuntu/focal 容器没装
    python3（零升级比对用 join/comm/awk 纯 bash）与 dbus-session-bus 提供者——用 verify-baseline
    夹具（只装缺失，绝不覆盖容器已有版本）。
14. **零升级断言**：装前装后 dpkg 快照比对（changed/removed 必须为空）——ldd 门禁抓不住
    "系统组件被升级"这类事故，双保险必须独立成断言。

### 跨发行版
15. **GCC 运行时严格钉死**：见关键技术 #5；教训是"任何带 (= 完全相同版本串) 依赖的包
    都不可跨源携带"。
16. **usr-merge 双路径**：见关键技术 #4；ldconfig 路径和 dpkg 库路径可能不同，两条都试。
17. **focal 包 Conflicts 撞麒麟预装件（容器盲点）**：干净/无桌面容器永远测不出
    "闭包包 X 的 Conflicts 命中麒麟系统预装包 Y"——Y 只在真机上有。双防线：
    构建期把已知装饰性冲突件（adwaita-icon-theme-full）进黑名单；安装期对每个待装
    deb 解析 Conflicts/Replaces，目标已装且不在批内 → 跳过+告警（失败方向安全）。
    新发版务必带版本后缀递增（-NkylinN），旧 tag 资产留作历史。

### 工具/流程
18. **Windows 宿主 grep 假象**：MSYS2 会把前导 `/` 的模式参数转成 Windows 路径
    （`grep "/usr/bin/foo$"` 在 Git Bash 不命中）——本机测试加 `MSYS_NO_PATHCONV=1` 复跑，
    目标为 Linux 的脚本不要为迁就 MSYS 改写。
19. **Meson/Qt 版本组合**：qt5.preprocess 的 API 在 meson 0.63 与新版差异大
    （moc → moc_headers → extra_args 缺失）——钉 meson 0.63.3 后用手动 custom_target 最稳。
20. **GitHub 通道**：push 多次重试（当天最多 11 连败）；断连时 api.github.com 往往独活，
    Git Data API（trees+commits+refs 三调用）可单提交推多文件；恢复后 `git rebase origin/master`
    自动跳过等价重复提交完成对齐。
21. **release job 无 git 上下文**：job 没有 checkout 步骤时，`gh release create` 报
    `fatal: not a git repository`——step 显式 `GH_REPO: ${{ github.repository }}`（gh 支持
    该环境变量替代 git 推断）。
22. **tag 重跑用旧 workflow**：GitHub 对 tag run 的重跑/失败 job 重跑永远用 **tag 指向
    commit 的旧 workflow 文件**——修 master 的 workflow 后必须删 tag 重打到含修复的 HEAD
    （tag 无 release 时删除安全；已有 release 时用 `gh release delete` 后重发）。
23. **CI 容器对"目标机特有状态"全盲（2026-12 三连事故元凶）**：干净/无桌面容器里
    ① 预装 engrampa 的 dpkg 文件归属冲突（679 路径）测不出——需要**文本基线求交门禁**；
    ② "装着共存对手"的 gsettings 缺键崩溃（g_error abort）测不出——需要
    **coexist job 真装对手包后启动**；③ 条件构建静默跳过插件照样全绿——需要
    **载荷自检 die + 安装后断言**。铁律：任何"目标机一定装着 X / 一定缺失 Y"的假设，
    CI 必须有一个 job 把该状态真的造出来验一遍，且"缺失=die"而非"缺失=WARNING"。
24. **meson 0.63 解析器不吃三目表达式**：`A = [x] if cond else []` 报
    "Expecting endif got if"（0.63 mparser 对该位置三目支持不全）——一律改写为
    普通 if/else 赋值。本地防回归：`python -c "from mesonbuild import mparser; ..."`
    对全部 meson.build 做 AST 解析（pip meson==0.63.3，CI 同款钉版），
    提交前 10 秒跑一遍，别等 CI 红。

---

## 五、待办 / 已知边界

- 命名模板/预设密码默认存 dconf 明文（见注意事项 #5）。
- help yelp 目标已改名 `bamboozip`（安装路径不再与 engrampa 相交）；仅 `figures/` 图片**文件名**仍保留 `engrampa_*` 前缀（无路径冲突，非必需，未重命名）。
- autotools 遗留文件（Makefile.am/configure.ac）未随改名同步——meson/CI 路径不用它们。
- verify-kylin 容器缺桌面（peony 不在），右键菜单行为以真机抽验为准。
- 上游 builds.yml/release.yml 已 disable_manually（防止重复构建/发版冲突，可随时重新启用）。
- **3kylin1 focal verify 红灯真因（非 flake）**：`verify-baseline-kylin/dbus` 夹具从 `archive.kylinos.cn` 下载时被**截断**（`lzma: unexpected end of input`），而下载循环用裸 `[ -f ]` 把半成品当"已下载"跳过 → 坏夹具被打进产物。修复（`04825d1`）：`deb_ok()`（`dpkg-deb -I/-c` 全解 control+data）+ 循环改"完整才跳过、截断删除重拉" + 构建期 `validate_debs()` 硬门禁（任一坏 deb 即 build 失败，绝不进产物）。此后 run 49731812939 / tag run 49786844645 全绿，L5 审计 0 FAIL。
- **报告（外部独立 dpkg 实测）核实结论**：P0a（force-overwrite 残留机升级会删 679 个 engrampa 文件）与 P0b（已装旧版时离线包非交互静默中止）均**真**；"菜单无 BambooZIP 标识"与"CI 无门禁/无 coexist"两条**误**（`43bb1e4` 已加前缀、`04825d1` 已有 5-job workflow+相交门禁+coexist+完整性门禁）。
- **4kylin1 加固**：`install-offline.sh` 非交互+已装旧版时由"静默 die"改为"自动继续 + 醒目日志"（`BAMBOOZIP_OFFLINE_STRICT=1` 可保留旧硬中止），避免"装了但没生效"。版本默认 3kylin1→4kylin1。
- **force-overwrite 残留机安全升级序**（engrampa 必保可用）：`dpkg -i 离线包` → `sudo BAMBOOZIP_OFFLINE_YES=1 /usr/lib/bamboozip-offline/install-offline.sh`（4kylin1 起可省略该变量）→ `sudo apt-get install --reinstall engrampa engrampa-common`（还原被删帮助/图标）→ 验证三者 `ii` 且双双 `--version`。
- **5kylin1**：③④ 菜单设置项（`--naming-settings` CLI + 右键「BambooZIP 设置…」，可配命名模板/默认密码）+ D 无源残留机修复：包内 `restore-engrampa.sh`（backup/restore/full，tar 备份 `dpkg -L engrampa*` 后还原，不动 engrampa 包文件）。
- **6kylin1**：② NLS 中文界面。根因不是运行时 locale 而是构建：meson port 从未定义 `ENABLE_NLS`/`LOCALEDIR`，全部 `#ifdef ENABLE_NLS`（bindtextdomain/`_()`→dgettext）被编译掉 → UI 恒英文，尽管 zh_CN.mo 已装。修复（`8abb8d4`）：根 meson.build 补 `config_data.set('ENABLE_NLS',1)` + 引号 LOCALEDIR；无显式非 C locale 时 `setenv("LC_MESSAGES","zh_CN.UTF-8",0)`。二进制验证：5kylin1 无 dgettext/zh_CN.UTF-8 符号，6kylin1 有。
- **7kylin1**：① UKUI 右键菜单不出现（GFB-020 源码比对定因）。peony `plugin-manager.cpp` 读插件 `.qtmetadata` 的 `version` 与宿主 `VERSION`（`3.2.2`，qmake 钉版，与 deb 版 `3.20.4.14_0k3.11gf2.23` 无关）比对，缺失/不符即 `continue` **静默跳过**（无日志）。CI 实证两项关键坑：(a) 构建容器 focal Qt 5.12.8 的 moc 既静默吞掉 `Q_PLUGIN_METADATA` 的 `FILE` 参数、也不把 `Q_CLASSINFO` 序列化进 `.qtmetadata`；(b) 麒麟归档 `libqt5core5a` 实为 `5.12.8+dfsg-0kylin1k3`（与 focal 同源），Qt 5.12 无公开 metadata API，宿主 peony 自行解析 `.qtmetadata` 二进制段。从麒麟官方 `peony-open-terminal`（`3.2.2+1009`）提取真实 `.so` 逐字节比对：官方段 111B = 我们的 93B 基段在 `0xff` 尾前多出 16B 版本块 `04 a1 67 "version" 65 "3.2.2"`（类名长度差 2B）。最终修复（`2a8b57a`，tag `v1.28.5-bamboozip7`）：`peony/bamboozip-plugin.json` + `peony-plugin-version` meson 选项 setup 期三方交叉校验 + `peony/patch-qtmetadata.py`（纯标准库 ELF 过滤器，打包前将官方版本块克隆进 `.qtmetadata` 并移位段数据/段表/程序头/symtab/reloc，自解析校验）+ 官方 111B 样本 `peony/ref-qtmetadata-official.bin` + 构建期形状门禁 `peony/verify-qtmetadata-shape.py`（帧 24B + 版本块 16B + `0xff` 尾逐字节同构）+ 裸串自检/verify-kylin 断言 + postinst 宿主 `libpeony.so.3` 告警。真机验证：`strings /usr/lib/aarch64-linux-gnu/peony-extensions/libpeony-menu-plugin-bamboozip.so | grep -a 3.2.2` 命中后 `pkill peony` 即可见菜单。
- **8kylin1**（tag `v1.28.5-bamboozip8`）：全面替换 BambooZIP v2 应用图标（512×512 RGBA 透明底无文字，Lanczos 缩放生成 `16/22/24/32/48/64/128/256/512` 全 9 尺寸 `data/icons/*/apps/bamboozip.png`），并删除上游遗留的旧蓝色 engrampa 矢量图 `data/icons/scalable/apps/bamboozip.svg` 及其 `data/icons/meson.build` 安装项（避免 UKUI 开始菜单/任务栏/HiDPI 优先命中旧 SVG）。
