#!/bin/bash
# check-collisions.sh —— BambooZIP 载荷路径冲突门禁
#
# 断言: 待发布 .deb 不包含 engrampa / engrampa-common 拥有的任何【文件】路径。
# 目标机装着 engrampa 时, 同路径文件会让 dpkg 报 "trying to overwrite" 拒装
# (1.28.5-2kylin1 真机事故实证: 96 语言 help 目录 + 7 个图标共 679 条冲突)。
#
# 只读文本清单, 不安装、不联网, 可在任意构建阶段跑。
#
# 用法: check-collisions.sh <bamboozip.deb> [refs-dir]
#   refs-dir 默认 = 脚本同级 refs/, 放 *.filelist (dpkg -L / dpkg-deb -c 的
#   原始输出均可) 或 *.deb
#
# 退出码: 0 = 零相交; 1 = 有冲突; 2 = 用法/基线缺失
set -u

DEB="${1:?usage: check-collisions.sh <bamboozip.deb> [refs-dir]}"
REFDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/refs"
[ $# -ge 2 ] && REFDIR="$2"

[ -f "$DEB" ] || { echo "ERROR: $DEB not found" >&2; exit 2; }
{ compgen -G "$REFDIR/*.deb" >/dev/null || compgen -G "$REFDIR/*.filelist" >/dev/null; } \
  || { echo "ERROR: no baseline (*.deb / *.filelist) in $REFDIR" >&2; exit 2; }

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# 归一化: 去行首空白、去【任意层数】的 ./ 前缀(注意: dpkg-deb -c 对某些包
# 输出 "././usr/..." 双前缀, 只剥一层会导致求交永远为 0 = 假绿)、
# 去目录条目、去空行
norm() {
    sed -E 's|^[[:space:]]*||; s|^(\./)+||' | grep -v '/$' | grep -v '^$' | sort -u
}

# deb 载荷里的文件路径(dpkg-deb -c 第 6 列为路径)
paths_of_deb() {
    dpkg-deb -c "$1" | awk '{print $6}' | norm
}

# 文本清单(兼容 dpkg -L 与 dpkg-deb -c 的原始输出)
paths_of_filelist() {
    norm < "$1"
}

: > "$tmp/ref.all"
nref=0
for ref in "$REFDIR"/*.deb; do
    [ -e "$ref" ] || continue
    paths_of_deb "$ref" >> "$tmp/ref.all"
    nref=$((nref+1))
    echo "baseline(deb): $(dpkg-deb -f "$ref" Package) $(dpkg-deb -f "$ref" Version)" >&2
done
for fl in "$REFDIR"/*.filelist; do
    [ -e "$fl" ] || continue
    paths_of_filelist "$fl" >> "$tmp/ref.all"
    nref=$((nref+1))
    echo "baseline(filelist): $(basename "$fl") ($(paths_of_filelist "$fl" | wc -l) 个文件)" >&2
done
[ "$nref" -gt 0 ] || { echo "ERROR: refs dir matched nothing" >&2; exit 2; }
sort -u "$tmp/ref.all" -o "$tmp/ref.all"

paths_of_deb "$DEB" > "$tmp/new"
# 守卫: 读不到载荷(dpkg-deb 缺失/格式异常)绝不出"零相交"假绿
[ -s "$tmp/new" ] || { echo "ERROR: could not read any path from $DEB (dpkg-deb missing?)" >&2; exit 2; }
comm -12 "$tmp/ref.all" "$tmp/new" > "$tmp/hit"
n=$(wc -l < "$tmp/hit")

if [ "$n" -ne 0 ]; then
    echo "FAIL: $(basename "$DEB") 与 engrampa 基线有 $n 个同路径文件;" \
         "目标机已装 engrampa 时 dpkg 会拒绝安装(trying to overwrite)。" >&2
    echo "---- 前 10 条 ----" >&2
    head -10 "$tmp/hit" >&2
    echo "---- 按目录归类 ----" >&2
    sed 's|/[^/]*$||' "$tmp/hit" | sort | uniq -c | sort -rn | head -10 >&2
    exit 1
fi

echo "OK: $(basename "$DEB") 与 $nref 份基线清单零路径相交"
exit 0
