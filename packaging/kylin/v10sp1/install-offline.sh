#!/bin/bash
# bamboozip-offline 目标机安装脚本 —— 麒麟 V10 SP1 (arm64)
#
# 铁律(与项目麒麟适配指南一致):
#   1. 依赖闭包只装"目标机缺失"的包,绝不升级/替换任何已安装包
#      (没有任何版本比较后的"升级"分支);
#   2. BambooZIP 与预装 engrampa 不同包名,且载荷与其文件零相交
#      (由构建期 check-collisions 门禁强制,≥1.28.5-3kylin1),dpkg 层面真共存;
#   3. 装完 ldd 复验,报告"全部就绪"或"仍缺清单",不静默失败。
#
# 用法: sudo /usr/lib/bamboozip-offline/install-offline.sh
#   BAMBOOZIP_OFFLINE_YES=1 跳过交互确认(CI 用)
set -u

DIR=/usr/lib/bamboozip-offline
LOG=/var/log/bamboozip-offline-install.log

log()  { echo "[bamboozip-offline] $*" | tee -a "$LOG"; }
die()  { echo "[bamboozip-offline] ERROR: $*" | tee -a "$LOG" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "must run as root (sudo)"

DEBS_DIR="$DIR/debs"
PKGS_DIR="$DIR/pkgs"
[ -d "$DEBS_DIR" ] || die "$DEBS_DIR missing"
[ -d "$PKGS_DIR" ] || die "$PKGS_DIR missing"

# ---------------------------------------------------------------- 提醒与确认
INSTALLED_VER="$(dpkg-query -W -f='${Version}' bamboozip 2>/dev/null || true)"
MAIN_DEB="$(ls "$PKGS_DIR"/bamboozip_*.deb 2>/dev/null | head -1)"
[ -n "$MAIN_DEB" ] || die "bamboozip main deb not found in $PKGS_DIR"
MAIN_VER="$(dpkg-deb -f "$MAIN_DEB" Version)"
ARCH_DEB="$(dpkg-deb -f "$MAIN_DEB" Architecture)"
[ "$ARCH_DEB" = "$(dpkg --print-architecture)" ] \
    || die "architecture mismatch: bundle is $ARCH_DEB, host is $(dpkg --print-architecture)"

if [ -n "$INSTALLED_VER" ] && [ "$INSTALLED_VER" != "$MAIN_VER" ]; then
    log "================================================================"
    log "检测到本机已安装 BambooZIP $INSTALLED_VER,即将升级为 $MAIN_VER(重跑安装)。"
    log "================================================================"
    if [ "${BAMBOOZIP_OFFLINE_YES:-0}" != "1" ]; then
        if [ -t 0 ]; then
            read -r -p "继续? [y/N] " ans
            case "$ans" in
                y|Y|yes|YES) ;;
                *) die "aborted by user" ;;
            esac
        elif [ "${BAMBOOZIP_OFFLINE_STRICT:-0}" = "1" ]; then
            die "非交互环境(systemd-run)检测到已装 BambooZIP $INSTALLED_VER。
  为防误操作,自动安装已中止。请确认后手动执行:
      sudo BAMBOOZIP_OFFLINE_YES=1 $0"
        else
            # 默认策略(非交互): 自动继续升级,但日志醒目提示。用户装离线包即
            # 表达"我要装这一版"的意图,静默中止反而造成"装了但没生效"的
            # 不可预见问题(2kylin1 残留机实证)。红线不变: 只升级 bamboozip
            # 本体 + 装缺失依赖,系统组件仍零升级。要保留旧的硬中止设 STRICT=1。
            log "================================================================"
            log "WARNING(非交互,自动继续): 将升级 bamboozip $INSTALLED_VER -> $MAIN_VER。"
            log "  仅升级 bamboozip 本体 + 安装缺失依赖;系统组件保持零升级。"
            log "  如需禁止非交互自动升级,请设 BAMBOOZIP_OFFLINE_STRICT=1 重跑。"
            log "================================================================"
        fi
    fi
fi

# ------------------------------------------------ 只装缺失(零升级,无版本比较)
# objc 家族(unar/gnustep 链)依赖 libobjc4;libobjc4 与 gcc-10-base 之间是
# "严格等于"钉版本,只能取自麒麟自家归档(debs-kylin/)。因此安装分两批:
#   主批   = 与目标版本无关的闭包(失败即致命);
#   目标批 = objc 家族 + 麒麟 libobjc4(在非麒麟系统上可能因版本钉死装不上,
#            失败降级为醒目告警 —— unar(含 rar 支撑)在该机不可用)。
OBJC_FAMILY="unar gnustep-base-common gnustep-base-runtime gnustep-common libgnustep-base1.26"

is_objc_family() {
    case " $OBJC_FAMILY " in
        *" $1 "*) return 0 ;;
    esac
    return 1
}

TO_INSTALL=()
TO_INSTALL_OBJC=()

# ---- 冲突预检(真机实证): focal 包的 Conflicts/Replaces 可能指向
# "麒麟已预装、且不在本批内"的包(实证: focal adwaita-icon-theme-full
# Conflicts 麒麟 adwaita-icon-theme, 装它要求反配置系统包, dpkg 拒绝)。
# 红线是绝不覆盖/反配置系统包: 命中时跳过该包并醒目告警(降级为功能缺口,
# 若影响运行库, 后续 ldd 门禁会大声报错)。冲突双方都在批内(都缺失)时,
# dpkg 批内反配置是安全的, 保留。
BUNDLE_PKG=" "
for deb in "$DEBS_DIR"/*.deb "$DIR"/debs-kylin/*.deb; do
    [ -e "$deb" ] || continue
    BUNDLE_PKG="$BUNDLE_PKG$(dpkg-deb -f "$deb" Package) "
done

CONFLICT_HIT=""
conflicts_with_system() {   # $1=deb; 命中则返回 0 并置 CONFLICT_HIT
    local line target st
    for line in \
        "$(dpkg-deb -f "$1" Conflicts 2>/dev/null || true)" \
        "$(dpkg-deb -f "$1" Replaces  2>/dev/null || true)"; do
        [ -n "$line" ] || continue
        for target in $(printf '%s' "$line" | tr ',()' '  '); do
            [ -n "$target" ] || continue
            case "$BUNDLE_PKG" in *" $target "*) continue ;; esac
            st="$(dpkg-query -W -f='${Status}' "$target" 2>/dev/null || true)"
            if [ "$st" = "install ok installed" ]; then
                CONFLICT_HIT="$target"
                return 0
            fi
        done
    done
    return 1
}

for deb in "$DEBS_DIR"/*.deb; do
    [ -e "$deb" ] || continue
    pkg="$(dpkg-deb -f "$deb" Package)"
    state="$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null || true)"
    if [ "$state" = "install ok installed" ]; then
        log "skip (already installed): $pkg"
    elif conflicts_with_system "$deb"; then
        echo "[bamboozip-offline] WARNING: skipping $pkg - its Conflicts/Replaces" >&2
        echo "[bamboozip-offline] hits pre-installed system package '$CONFLICT_HIT'." >&2
        echo "[bamboozip-offline] Not touching system packages (zero-upgrade red line);" >&2
        echo "[bamboozip-offline] missing functionality may remain - check ldd gate below." >&2
        log "skip (conflicts with installed system pkg $CONFLICT_HIT): $pkg"
    elif is_objc_family "$pkg"; then
        TO_INSTALL_OBJC+=("$deb")
        log "to install (missing):      $pkg [target-specific]"
    else
        TO_INSTALL+=("$deb")
        log "to install (missing):      $pkg"
    fi
done

if [ "${#TO_INSTALL[@]}" -gt 0 ]; then
    log "installing ${#TO_INSTALL[@]} missing dependency package(s) ..."
    # 安装策略(CI 实证演化):
    #   dpkg -i 按档案字母序处理 —— 解包期 Pre-Depends 时序(gawk 先于
    #   libmpfr6)与配置期顺序(dconf-gsettings-backend 先于其依赖的
    #   dconf-service)都会留下未配置项。两遍 dpkg -i 保证全部解包,
    #   再用 dpkg --configure -a 按依赖拓扑完成配置;
    #   最终以"本清单包全部 ii 状态"判定成败,不看 dpkg -i 的中间退出码。
    if ! dpkg -i -- "${TO_INSTALL[@]}" >>"$LOG" 2>&1; then
        log "first dpkg pass reported errors (expected for ordering), retrying"
        dpkg -i -- "${TO_INSTALL[@]}" >>"$LOG" 2>&1 || true
    fi
    if ! dpkg --configure -a >>"$LOG" 2>&1; then
        echo "[bamboozip-offline] dpkg --configure -a FAILED. Error context from $LOG:" >&2
        grep -inE -B2 -A8 'error|fail' "$LOG" | tail -80 >&2 || true
        die "configure stage failed for dependency closure - see $LOG"
    fi
    BAD_STATE=""
    for deb in "${TO_INSTALL[@]}"; do
        p="$(dpkg-deb -f "$deb" Package)"
        st="$(dpkg-query -W -f='${Status}' "$p" 2>/dev/null || true)"
        [ "$st" = "install ok installed" ] || BAD_STATE="$BAD_STATE $p"
    done
    if [ -n "$BAD_STATE" ]; then
        echo "[bamboozip-offline] packages not fully configured after install:$BAD_STATE" >&2
        dpkg --audit >&2 || true
        die "dependency closure incomplete - see $LOG"
    fi
else
    log "all main-batch dependency packages already satisfied"
fi

# ---- 目标敏感批: objc 家族 + 麒麟 libobjc4(尽力而为) ----
KYLIN_DEBS=()
for deb in "$DIR"/debs-kylin/*.deb; do
    [ -e "$deb" ] && KYLIN_DEBS+=("$deb")
done
if [ "${#TO_INSTALL_OBJC[@]}" -gt 0 ] || [ "${#KYLIN_DEBS[@]}" -gt 0 ]; then
    log "installing target-specific batch (${#TO_INSTALL_OBJC[@]} objc-family + ${#KYLIN_DEBS[@]} Kylin debs) ..."
    set -- "${TO_INSTALL_OBJC[@]}" "${KYLIN_DEBS[@]}"
    dpkg -i -- "$@" >>"$LOG" 2>&1 || dpkg -i -- "$@" >>"$LOG" 2>&1 || true
    dpkg --configure -a >>"$LOG" 2>&1 || true
    UNAR_STATE="$(dpkg-query -W -f='${Status}' unar 2>/dev/null || true)"
    if [ "$UNAR_STATE" = "install ok installed" ]; then
        log "target-specific batch installed (unar/RAR support active)"
    else
        echo "[bamboozip-offline] WARNING: target-specific batch failed on this machine." >&2
        echo "  unar (RAR 支撑) 及 gnustep 依赖未能配置,常见原因:本机 gcc-10-base" >&2
        echo "  版本与麒麟归档的 libobjc4 钉死版本不一致。其余功能不受影响。" >&2
        grep -inE -B2 -A8 'error|dependency problems' "$LOG" | tail -40 >&2 || true
        log "WARNING: unar/RAR support unavailable on this machine (see above)"
    fi
fi

# ------------------------------------------------ 应用本体
log "installing bamboozip $MAIN_VER (this is the point of this bundle)"
dpkg -i -- "$MAIN_DEB" >>"$LOG" 2>&1 \
    || die "dpkg -i failed for bamboozip main deb - see $LOG"
dpkg --configure -a >>"$LOG" 2>&1 || true

# ---------------------------------------------------------------- 复验
log "verifying ..."

MISSING_LIBS="$(ldd /usr/bin/bamboozip 2>/dev/null | grep 'not found' || true)"
if [ -n "$MISSING_LIBS" ]; then
    log "ldd check FAILED - unresolved libraries:"
    echo "$MISSING_LIBS" | tee -a "$LOG"
    die "see $LOG"
fi
log "ldd check: OK (no 'not found')"

VER_OUT="$(/usr/bin/bamboozip --version 2>/dev/null || true)"
APP_VER="${MAIN_VER%%-*}"   # deb 版本取上游部分(1.28.5-1kylin1 -> 1.28.5)
case "$VER_OUT" in
    *"$APP_VER"*) log "bamboozip --version: $VER_OUT" ;;
    *) die "bamboozip --version unexpected: '$VER_OUT' (expected $APP_VER)" ;;
esac

MISSING_TOOLS=""
for tool in 7z zip unzip cpio; do
    command -v "$tool" >/dev/null 2>&1 || MISSING_TOOLS="$MISSING_TOOLS $tool"
done
if [ -n "$MISSING_TOOLS" ]; then
    log "ERROR: core external tools still missing:$MISSING_TOOLS"
    exit 2
fi
log "core external tools present: 7z zip unzip cpio"

# unar/lsar(RAR 支撑)属目标敏感批,缺失仅告警(见上文 target-specific batch)
for tool in unar lsar; do
    command -v "$tool" >/dev/null 2>&1 || log "WARNING: $tool unavailable (RAR support off on this machine)"
done

# 收尾缓存刷新(与主包 postinst 幂等一致)
command -v glib-compile-schemas >/dev/null 2>&1 \
    && glib-compile-schemas /usr/share/glib-2.0/schemas >>"$LOG" 2>&1 || true

log "================================================================"
log "全部就绪: bamboozip $MAIN_VER 及依赖、外部格式工具均已可用。"
log "================================================================"
exit 0
