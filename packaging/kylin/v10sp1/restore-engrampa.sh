#!/bin/bash
# restore-engrampa.sh — 无源/离线环境下保护并还原 engrampa 文件
#
# 背景: 曾用 --force-overwrite 装过 2kylin1 的机器, dpkg 把约 679 个
# engrampa 帮助/图标文件的归属记到了 bamboozip 名下。把 bamboozip 升级到
# 3/4kylin1 时, dpkg 会删掉这些"旧包有、新包没有"的文件, 导致 engrampa 的
# F1 帮助与工具栏/菜单图标丢失(本体仍可启动)。本脚本在无网络/无源条件下,
# 用"升级前本地备份 + 升级后还原"保住 engrampa 完整可用, 全程不碰网络。
#
# 用法(root):
#   sudo restore-engrampa.sh backup           # 升级前: 备份 engrampa 现有文件
#   sudo restore-engrampa.sh restore          # 升级后: 还原被删的文件
#   sudo restore-engrampa.sh full <离线deb>    # 一键: 备份→装离线包→还原→校验
#   sudo restore-engrampa.sh status           # 查看当前状态
#
# 说明: 对"干净机"(没装过 2kylin1) 也安全 —— 升级不会删文件, 还原是空操作。
set -u

# 注意: 系统归档管理器包/二进制名为 engrampa / engrampa-common(MATE 衍生),
# 不是 bamboozip。备份只取这两包 dpkg 登记的常规文件。
BACKUP="/root/engrampa-backup.tgz"
MANIFEST="/root/engrampa-files.txt"

log(){ echo "[restore-engrampa] $*"; }
die(){ echo "[restore-engrampa] ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "must run as root (sudo)"

# 收集 engrampa / engrampa-common 当前拥有的"常规文件"(只取 [ -f ], 跳过目录,
# 避免 tar 递归进共享目录误打包别家文件)。
collect_files() {
    { dpkg -L engrampa-common 2>/dev/null; dpkg -L engrampa 2>/dev/null; } |
    while read -r p; do
        [ -n "$p" ] || continue
        [ -f "$p" ] && echo "$p"
    done > "$MANIFEST"
}

cmd_backup() {
    log "collecting engrampa file list ..."
    collect_files
    local n
    n="$(wc -l < "$MANIFEST")"
    [ "$n" -gt 0 ] || die "no engrampa files found (engrampa not installed?)"
    log "backing up $n path(s) -> $BACKUP"
    # 已缺失的文件 tar 会跳过并告警, 属正常, 故容忍非零退出
    tar czf "$BACKUP" -T "$MANIFEST" 2>/dev/null || true
    [ -s "$BACKUP" ] || die "backup archive is empty"
    log "backup done: $(wc -c < "$BACKUP") bytes -> $BACKUP"
    log "next: 升级 bamboozip, 然后运行: $0 restore"
}

verify() {
    local missing=0
    for f in /usr/bin/engrampa \
             /usr/share/help/C/engrampa/figures/engrampa_home.png; do
        if [ ! -e "$f" ]; then
            log "  MISSING: $f"
            missing=1
        fi
    done
    local ev bv
    ev="$(engrampa --version 2>/dev/null || true)"
    bv="$(bamboozip --version 2>/dev/null || true)"
    log "engrampa : ${ev:-<未启动>}"
    log "bamboozip: ${bv:-<未安装/未启动>}"
    if [ -x /usr/bin/bamboozip ] && ldd /usr/bin/bamboozip 2>/dev/null | grep -q 'not found'; then
        log "  bamboozip ldd 有 'not found' —— 依赖未装齐, 先跑 install-offline.sh"
    fi
    if [ "$missing" -eq 0 ]; then
        log "VERIFY OK: engrampa 关键文件在位"
    else
        log "VERIFY: 仍有 engrampa 文件缺失(见上), 请检查备份是否完整"
    fi
}

cmd_restore() {
    [ -s "$BACKUP" ] || die "未找到备份 $BACKUP (先运行: $0 backup)"
    log "restoring engrampa files from $BACKUP"
    tar xzf "$BACKUP" -C / 2>/dev/null || true
    log "restore done; verifying ..."
    verify
}

cmd_full() {
    local deb="${1:-}"
    [ -n "$deb" ] && [ -f "$deb" ] || die "用法: $0 full <bamboozip-offline_*.deb>"
    log "===== PHASE 1/4: 备份 engrampa ====="
    cmd_backup
    log "===== PHASE 2/4: 安装/升级 bamboozip ($deb) ====="
    dpkg -i "$deb" || die "dpkg -i 失败, 见上方输出"
    if [ -x /usr/lib/bamboozip-offline/install-offline.sh ]; then
        # YES=1 跳过交互确认; 4kylin1 起非交互本就自动继续, 双保险
        BAMBOOZIP_OFFLINE_YES=1 /usr/lib/bamboozip-offline/install-offline.sh \
            || log "WARN: install-offline.sh 返回非零, 请查看 /var/log/bamboozip-offline-install.log"
    else
        log "WARN: 未找到 install-offline.sh, 跳过依赖安装"
    fi
    log "===== PHASE 3/4: 还原 engrampa 文件 ====="
    cmd_restore
    log "===== PHASE 4/4: 校验 ====="
    verify
    log "完成。engrampa 与 bamboozip 应共存且双双可用。"
}

cmd_status() {
    echo "备份档  : $([ -s "$BACKUP" ] && echo "present ($(wc -c < "$BACKUP") bytes)" || echo missing)"
    echo "清单    : $([ -s "$MANIFEST" ] && echo "$(wc -l < "$MANIFEST") 文件" || echo missing)"
    echo "包状态  :"
    dpkg-query -W -f='${db:Status-Abbrev}  ${Package} ${Version}\n' \
        engrampa engrampa-common bamboozip 2>/dev/null || echo "  (dpkg 查询无输出)"
    echo "engrampa 抽样文件:"
    for f in /usr/bin/engrampa /usr/share/help/C/engrampa/figures/engrampa_home.png; do
        echo "  $([ -e "$f" ] && echo present || echo MISSING)  $f"
    done
}

case "${1:-}" in
    backup)  cmd_backup ;;
    restore) cmd_restore ;;
    full)    cmd_full "${2:-}" ;;
    status)  cmd_status ;;
    *) echo "用法: $0 {backup|restore|full <deb>|status}"; exit 2 ;;
esac
