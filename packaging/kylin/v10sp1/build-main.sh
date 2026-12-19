#!/usr/bin/env bash
# 构建 BambooZIP 主 deb(面向银河麒麟 V10 SP1 arm64;与预装 engrampa 共存)
#
# 运行环境: ubuntu:20.04 (focal) 容器, root, 能访问 apt 归档。
# focal 与麒麟 V10 SP1 同源(同 glibc 2.31 / GCC 9.3 / 包名),
# 构建产物在目标机无版本升级需求 —— 见项目 memory 的麒麟适配指南。
#
# 用法: packaging/kylin/v10sp1/build-main.sh [源码根目录] (默认: 脚本上上级上上级)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_ROOT="${1:-$SCRIPT_DIR/../../..}"
SRC_ROOT="$(cd "$SRC_ROOT" && pwd)"

VERSION="${BAMBOOZIP_PKG_VERSION:-1.28.5-7kylin1}"
ARCH="$(dpkg --print-architecture)"
GLIBC_BASELINE=2.31            # 麒麟 V10 SP1 / focal
MESON_PIN=0.63.3               # focal apt 的 meson 0.53 偏旧,钉 pip 版保证语法兼容
SUBMODULES_SHA=4074560e3642a53ace07b31baaf3f04c060dcd0b  # mate-submodules master 2023-08-30, 带 meson.build
MIRROR="${APT_MIRROR:-http://azure.archive.ubuntu.com/ubuntu}"
DIST_OUT="$SRC_ROOT/dist"

log()  { echo "[build-main] $*"; }
die()  { echo "[build-main] ERROR: $*" >&2; exit 1; }

# ---------------------------------------------------------------- apt 环境
configure_apt() {
    log "configuring apt (mirror=$MIRROR, timeouts, Check-Valid-Until=false)"
    sed -i "s|http://archive.ubuntu.com/ubuntu|$MIRROR|g; s|http://security.ubuntu.com/ubuntu|$MIRROR|g" \
        /etc/apt/sources.list || true
    cat > /etc/apt/apt.conf.d/99-ci <<'EOF'
Acquire::http::Timeout "30";
Acquire::https::Timeout "30";
Acquire::Check-Valid-Until "false";
APT::Get::AllowUnauthenticated "false";
EOF
    export DEBIAN_FRONTEND=noninteractive
    timeout 1200 apt-get update -y || die "apt-get update failed"
}

install_build_deps() {
    log "installing build dependencies"
    timeout 1800 apt-get install -y --no-install-recommends \
        build-essential ninja-build pkg-config git file dpkg-dev \
        curl xz-utils \
        python3-pip \
        libglib2.0-dev libgtk-3-dev libjson-glib-dev \
        libsm-dev libice-dev libmagic-dev \
        libcaja-extension-dev \
        qtbase5-dev qtbase5-dev-tools \
        gettext itstool yelp-tools libxml2-utils \
        || die "failed to install build dependencies"
    # 钉版本的 meson(focal 自带 0.53 与 1.28.5 的 meson 语法存在兼容风险)
    if ! meson --version >/dev/null 2>&1 || [ "$(meson --version 2>/dev/null)" != "$MESON_PIN" ]; then
        pip3 install --no-cache-dir "meson==$MESON_PIN" || die "pip install meson failed"
    fi
    log "meson $(meson --version), ninja $(ninja --version)"
}

# ------------------------------------------------------- mate-submodules
# 仓库内 submodule 检出(54fff1b, 2020)无 meson.build;wrap 文件指向未固定的
# master。这里钉住已知含 meson.build 的提交,克隆到 subprojects/ 复用,
# 使构建不依赖 wrap 的网络解析且可复现。
prepare_submodules() {
    local sub="$SRC_ROOT/subprojects/mate-submodules"
    if [ -f "$sub/meson.build" ]; then
        log "subprojects/mate-submodules already present"
        return
    fi
    log "fetching mate-submodules @ $SUBMODULES_SHA"
    git init -q "$sub"
    git -C "$sub" remote add origin https://github.com/mate-desktop/mate-submodules.git
    timeout 300 git -C "$sub" fetch -q --depth 1 origin "$SUBMODULES_SHA" \
        || die "failed to fetch mate-submodules"
    git -C "$sub" checkout -q FETCH_HEAD
}

# ------------------------------------------------------- 麒麟 libpeony-dev
# peony-qt(UKUI)右键插件只需头文件(纯接口实现,不链接 libpeony)。
# 头文件已 vendor 进仓库 peony/include/peony-qt/(见其 README 的来源/刷新方法)。
# 仅当 vendor 缺失时才回退到从麒麟归档取 libpeony-dev 解包;
# 取不到则 die(不再静默跳过 —— 缺插件出包会让 UKUI 右键菜单整体失效,
# 1.28.5-2kylin1 的教训:归档抖动被静默跳过,插件没进包,CI 仍绿)。
prepare_peony_headers() {
    local vend="$SRC_ROOT/peony/include/peony-qt/menu-plugin-iface.h"
    if [ -f "$vend" ]; then
        log "peony-qt headers vendored in repo (peony/include/peony-qt/), no network needed"
        return 0
    fi
    log "WARNING: vendored peony headers missing, falling back to Kylin libpeony-dev"
    log "fetching Kylin libpeony-dev headers (for the peony-qt plugin)"
    local idx="/tmp/kylin-10.1-main-Packages.gz"
    curl -sf --retry 4 --retry-delay 15 --max-time 240 -o "$idx" \
        "http://archive.kylinos.cn/kylin/KYLIN-ALL/dists/10.1/main/binary-arm64/Packages.gz" \
        || die "Kylin index unavailable and vendored headers missing - peony plugin cannot build"
    local fn
    fn="$(zcat "$idx" | awk '/^Package: libpeony-dev$/{f=1;next} f&&/^Filename:/{print $2; f=0}' || true)"
    [ -n "$fn" ] || die "libpeony-dev not in Kylin index and vendored headers missing - peony plugin cannot build"
    curl -sf --retry 5 --retry-delay 10 --max-time 240 -o /tmp/libpeony-dev.deb \
        "http://archive.kylinos.cn/kylin/KYLIN-ALL/$fn" \
        || die "libpeony-dev download failed and vendored headers missing - peony plugin cannot build"
    dpkg-deb -x /tmp/libpeony-dev.deb / \
        || die "failed to extract libpeony-dev headers"
    log "libpeony-dev headers installed: $(ls /usr/include/peony-qt/menu-plugin-iface.h 2>/dev/null || echo MISSING)"
    [ -f /usr/include/peony-qt/menu-plugin-iface.h ] \
        || die "peony headers incomplete after extraction"
}

# ---------------------------------------------------------------- meson 构建
run_build() {
    log "meson setup + ninja"
    rm -rf "$SRC_ROOT/build"
    # -Dcaja-actions=true: 右键菜单扩展(压缩为<模板名>/加密压缩),麒麟主源
    #   自带 caja 与 libcaja-extension1;未装 caja 的机器上扩展模块闲置无害
    # -Dpackagekit=false:   麒麟走自己的软件商店体系
    # 注意: focal 的 python3.8 argparse 对"选项之后跟 sourcedir 位置参数"会报
    # unrecognized arguments(CI 实证),故用规范形式: cwd=源码目录,只传 builddir
    ( cd "$SRC_ROOT" && \
      meson setup "$SRC_ROOT/build" --prefix=/usr --buildtype=release \
        -Dcaja-actions=true -Dpackagekit=false \
    ) || die "meson setup failed"
    ninja -C "$SRC_ROOT/build" || die "ninja failed"

    rm -rf "$SRC_ROOT/pkg-root"
    DESTDIR="$SRC_ROOT/pkg-root" ninja -C "$SRC_ROOT/build" install || die "DESTDIR install failed"
}

# ------------------------------------------------------- ELF Depends 生成
# 依赖集合由 ldd/objdump 反查 NEEDED 库 → 所属包得出。
# 版本下限策略(目标机 glibc 2.31 同源):
#   只对"下限有真实意义"的少数包写版本 —— glibc 基线(指南) + 上游
#   meson.build 声明的最低库版本;其余一律不带版本。
#   禁止用构建机版本当下限:focal 的 libgcc-s1 是 10.5(GCC10 家族),
#   麒麟 V10 SP1 可能随 GCC 9.x 家族的 libgcc-s1,dpkg 会拒绝 configure,
#   而 C 程序实际只用 GCC_3.0 级古老符号 —— 下限过狠反而装不上。
MIN_VERSIONS='libc6:2.31 libglib2.0-0:2.50 libgtk-3-0:3.22 libjson-glib-1.0-0:0.14'

gen_depends() {
    local elf
    # 含 caja 扩展模块(启用 caja-actions 后的 libcaja-bamboozip.so,
    # 其运行时依赖 libcaja-extension1 需进 Depends/闭包)
    for elf in "$SRC_ROOT"/pkg-root/usr/bin/bamboozip \
               "$SRC_ROOT"/pkg-root/usr/libexec/bamboozip/* \
               "$SRC_ROOT"/pkg-root/usr/lib/*/caja/extensions*/*.so ; do
        [ -f "$elf" ] || continue
        objdump -p "$elf" 2>/dev/null | sed -n 's/^ *NEEDED *\([^ ]*\)$/\1/p'
    done | sort -u | while read -r lib; do
        # 经 ldconfig 缓存把 soname 解析为真实库路径再查属主:
        # 直接 dpkg -S 按名字匹配会把 -dev 包的文件抢先命中(CI 实证混入
        # libglib2.0-dev)。NEEDED 均带版本后缀,与 dev 的无版本符号链接不冲突。
        # usr-merge 两面性(CI 实证各踩一次):
        #   - 多数包 dpkg 库记 usr/lib/...,而 ldconfig -p 打印 /lib/... 老路径
        #     → 必须 readlink -f 成真实路径再查;
        #   - 唯独 glibc 在 dpkg 库里仍记 /lib/... 老路径,readlink 反而查不到
        #     → 两条路径都试。
        # awk 不提前 exit、head 换全量读取的 sed —— SIGPIPE 红线(指南)。
        path="$(ldconfig -p | awk -v lib="$lib" '$1 == lib {print $NF}' | sed -n 1p || true)"
        [ -n "$path" ] || continue
        owner="$(dpkg -S "$path" 2>/dev/null | sed -n 1p | cut -d: -f1 || true)"
        if [ -z "$owner" ]; then
            rpath="$(readlink -f "$path")"
            if [ -n "$rpath" ] && [ "$rpath" != "$path" ]; then
                owner="$(dpkg -S "$rpath" 2>/dev/null | sed -n 1p | cut -d: -f1 || true)"
            fi
        fi
        [ -n "$owner" ] && printf '%s\n' "$owner"
    done | sed 's/:arm64$//' | sort -u | grep -vE -- '-(dev|doc|dbg)$' || true
}

gen_depends_field() {
    local deps=() p floor
    while read -r p; do
        [ -n "$p" ] || continue
        floor="$(printf '%s\n' $MIN_VERSIONS | awk -F: -v pkg="$p" '$1==pkg{print $2}')"
        if [ -n "$floor" ]; then
            deps+=("$p (>= $floor)")
        else
            deps+=("$p")
        fi
    done < <(gen_depends)
    local IFS=', '
    echo "${deps[*]}"
}

# ---------------------------------------------------------------- 组包
assemble_deb() {
    log "assembling control"
    local pkg_root="$SRC_ROOT/pkg-root"
    mkdir -p "$pkg_root/DEBIAN" "$DIST_OUT"

    local depends recommends
    depends="$(gen_depends_field)"
    # dpkg 控制字段语法: 多包必须逗号+空格分隔(空格分隔会 parse error,CI 实证)
    recommends="$(cut -d'|' -f1 "$SCRIPT_DIR/external-tools.list" | grep -v '^#' | grep -v '^$' | paste -sd, - | sed 's/,/, /g')"
    [ -n "$depends" ] || die "empty Depends - ELF scan failed"
    # 理智底线: BambooZIP 是 GTK 应用,Depends 缺 libgtk-3-0/libglib2.0-0
    # 说明 ELF 依赖解析静默退化(CI 实证: usr-merge 路径解析失败后只剩 libc6)
    case "$depends" in
        *libgtk-3-0*) ;;
        *) die "Depends sanity check: libgtk-3-0 missing ('$depends')" ;;
    esac
    case "$depends" in
        *libglib2.0-0*) ;;
        *) die "Depends sanity check: libglib2.0-0 missing ('$depends')" ;;
    esac

    sed -e "s/@@VERSION@@/$VERSION/g" \
        -e "s/@@ARCH@@/$ARCH/g" \
        -e "s|@@DEPENDS@@|$depends|g" \
        -e "s|@@RECOMMENDS@@|$recommends|g" \
        "$SCRIPT_DIR/control/main/control.in" > "$pkg_root/DEBIAN/control"

    install -m 755 "$SCRIPT_DIR/control/main/postinst" "$pkg_root/DEBIAN/postinst"
    install -m 755 "$SCRIPT_DIR/control/main/postrm"   "$pkg_root/DEBIAN/postrm"

    # doc 目录与许可(dpkg 警告清理)
    install -d "$pkg_root/usr/share/doc/bamboozip"
    install -m 644 "$SRC_ROOT/COPYING" "$pkg_root/usr/share/doc/bamboozip/copyright"

    log "Depends: $depends"
    log "Recommends: $recommends"

    log "dpkg-deb build"
    dpkg-deb --build --root-owner-group "$pkg_root" \
        "$DIST_OUT/bamboozip_${VERSION}_${ARCH}.deb" || die "dpkg-deb failed"
}

# ------------------------------------------------------- 载荷自检 + glibc 门禁
selfcheck() {
    local deb="$DIST_OUT/bamboozip_${VERSION}_${ARCH}.deb"
    log "payload self-check on $(basename "$deb")"
    local listing
    listing="$(dpkg-deb -c "$deb")"
    for path in \
        /usr/bin/bamboozip \
        /usr/share/applications/bamboozip.desktop \
        /usr/share/glib-2.0/schemas/org.mate.bamboozip.gschema.xml \
        /usr/share/bamboozip/packages.match \
        /usr/share/man/man1/bamboozip.1 \
    ; do
        # dpkg-deb -c 的路径带 ./ 前缀,按路径后缀+行尾锚定匹配($path 自带前导 /,
        # 模式不要再加 / —— 曾出现 "//usr/..." 双斜杠永不匹配的事故);
        # 不用 grep -q 于管道(指南红线: SIGPIPE 误杀生产端),grep 全量读取
        printf '%s\n' "$listing" | grep -- "$path\$" >/dev/null || die "payload self-check: $path NOT in deb"
    done
    # peony-qt 右键插件(麒麟 UKUI 桌面核心功能,缺失=右键无菜单):
    # 硬断言,不再 WARNING。缺它 = 目标机文件管理器无任何 BambooZIP 入口。
    printf '%s\n' "$listing" | grep "peony-extensions/libpeony-menu-plugin-bamboozip.so\$" >/dev/null \
        || die "payload self-check: peony-qt menu plugin NOT in deb (UKUI right-click would be dead)"
    # .qtmetadata 版本门禁(GFB-020: 宿主 peony plugin-manager 做
    # value("version") != VERSION → continue, 缺版本 = 插件被静默跳过,
    # UKUI 右键无菜单且无任何日志): moc 构建时把源树
    # peony/bamboozip-plugin.json 嵌入 .so, 版本串必须出现在二进制里,
    # 缺则硬失败 —— 不允许"没菜单的包"静默进件。
    local plugin_so expected_ver so_strings
    plugin_so="$(find "$SRC_ROOT/pkg-root" -name '*peony-menu-plugin-bamboozip*.so' | sed -n 1p)"
    [ -n "$plugin_so" ] || die "payload self-check: peony plugin .so not found in pkg-root"
    expected_ver="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' \
        "$SRC_ROOT/peony/bamboozip-plugin.json")"
    [ -n "$expected_ver" ] || die "payload self-check: cannot read version from peony/bamboozip-plugin.json"
    so_strings="$(strings "$plugin_so" 2>/dev/null || true)"
    if ! printf '%s\n' "$so_strings" | grep -qF "$expected_ver"; then
      # 版本以裸串形式存于 .qtmetadata(Qt5 二进制格式, 非 JSON 引号形式)
      # 失败诊断: 把 .qtmetadata 段原文打进日志, 下次红灯不用再猜
      log "payload self-check: dumping .qtmetadata section for diagnosis"
      objdump -s -j .qtmetadata "$plugin_so" 2>/dev/null || true
      die "payload self-check: .qtmetadata version \"$expected_ver\" not embedded in peony plugin .so (plugin would be silently skipped by peony)"
    fi
    log "payload self-check passed"

    log "glibc gate (baseline $GLIBC_BASELINE)"
    local max_sym sym elf bad=0
    for elf in "$SRC_ROOT"/pkg-root/usr/bin/bamboozip "$SRC_ROOT"/pkg-root/usr/libexec/bamboozip/*; do
        [ -f "$elf" ] || continue
        max_sym="$(objdump -T "$elf" 2>/dev/null | grep -oE 'GLIBC_[0-9]+\.[0-9]+' | sort -uV | tail -1 || true)"
        if [ -n "$max_sym" ]; then
            sym="${max_sym#GLIBC_}"
            if [ "$(printf '%s\n' "$GLIBC_BASELINE" "$sym" | sort -V | tail -1)" != "$GLIBC_BASELINE" ]; then
                echo "  FAIL: $(basename "$elf") requires $max_sym" >&2
                bad=1
            else
                echo "  ok: $(basename "$elf") max $max_sym"
            fi
        fi
    done
    [ "$bad" -eq 0 ] || die "glibc gate failed - binary requires newer glibc than $GLIBC_BASELINE"
    log "glibc gate passed"
}

# ------------------------------------------------ host .qtmetadata 形状门禁
# GFB-020 的宿主侧保证: 官方插件的 .qtmetadata 段在真机被 peony 正常加载。
# 我们把官方 111B 样本字节提交进仓库(peony/ref-qtmetadata-official.bin),
# 构建期断言"我们的段与官方样本逐字节同构(帧 24B + 版本块 16B + 0xff 尾)":
# 宿主解析器读得懂官方形状, 即读得懂我们的。纯 Python, 无网络无容器依赖。
# (曾试 QPluginLoader 编译测试件做宿主门禁: Qt 5.12 无 metadata API,
#  宿主 Qt=5.12.8 同源, 该路线不可行 —— 形状门禁是其可靠替代。)
verify_peony_shape() {
    log "verifying peony plugin .qtmetadata shape against official sample"
    local so
    so="$(find "$SRC_ROOT/pkg-root" -name '*peony-menu-plugin-bamboozip*.so' | sed -n 1p)"
    [ -n "$so" ] || die "verify-shape: peony plugin .so not found in pkg-root"
    python3 "$SRC_ROOT/peony/verify-qtmetadata-shape.py" < "$so" \
        || die "peony plugin .qtmetadata shape mismatch (host would silently skip the plugin)"
}

# ------------------------------------------------------- peony .qtmetadata 宿主版本门禁
# GFB-020: 宿主 peony 的 plugin-manager 比对 MetaData.version 与其 qmake
# VERSION(3.2.2), 不符 → 插件被静默跳过(无日志、无菜单)。构建容器的
# Qt 5.12 moc 不写版本对(既不支持 Q_PLUGIN_METADATA 的 FILE 参数, 也不
# 序列化 Q_CLASSINFO), 故在打包前把官方插件同构的 18 字节版本块
# (04 a1 67 "version" 65 "3.2.2", 逐字节克隆自 peony-extensions 官方样本)
# 插入 .qtmetadata 段(纯 Python ELF 移位, 见 peony/patch-qtmetadata.py 头部)。
patch_peony_plugin() {
    log "patching peony plugin .qtmetadata (host version gate, GFB-020)"
    local so expected tmp
    so="$(find "$SRC_ROOT/pkg-root" -name '*peony-menu-plugin-bamboozip*.so' | sed -n 1p)"
    [ -n "$so" ] || die "patch: peony plugin .so not found in pkg-root"
    expected="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' \
        "$SRC_ROOT/peony/bamboozip-plugin.json")"
    [ -n "$expected" ] || die "patch: cannot read version from peony/bamboozip-plugin.json"
    tmp="$so.tmp-patch"
    python3 "$SRC_ROOT/peony/patch-qtmetadata.py" "$expected" < "$so" > "$tmp" \
        || die "patch-qtmetadata failed"
    cat "$tmp" > "$so"
    rm -f "$tmp"
    log "peony plugin .qtmetadata patched (version $expected embedded)"
}

main() {
    configure_apt
    install_build_deps
    prepare_submodules
    prepare_peony_headers
    run_build
    patch_peony_plugin
    verify_peony_shape
    assemble_deb
    selfcheck
    log "DONE: $DIST_OUT/bamboozip_${VERSION}_${ARCH}.deb"
}

main "$@"
