#!/bin/sh
#
#  install.sh
#  ScreenPresenter
#
#  Created by Sun on 2026/11/27.
#
# 一键安装或更新 ScreenPresenter：
#
#   curl -fsSL https://raw.githubusercontent.com/HapticTide/ScreenPresenter/main/install.sh | sh
#
# 发布产物采用 ad-hoc 签名且未公证。浏览器下载会附带 macOS 隔离属性（quarantine），
# 首次启动会被门禁（Gatekeeper）拦截；curl 下载不会附加该属性，安装后可直接打开，无需执行 xattr。
# 再次运行本脚本即可更新。设置 SCREENPRESENTER_DEST 可安装到 /Applications 以外的目录。
set -eu

fail() {
    printf 'screenpresenter: %s\n' "$1" >&2
    exit 1
}

# 将全部逻辑放在 main 中并在末行调用，防止脚本仅下载一半时执行残缺命令。
main() {
    [ "$(uname -s)" = Darwin ] || fail "ScreenPresenter 仅支持 macOS。"
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ] || fail "ScreenPresenter 需要 macOS 13 (Ventura) 或更高版本。"

    # 普通（非管理员）账户无法写入 /Applications，自动回退至 ~/Applications。
    dest=${SCREENPRESENTER_DEST:-/Applications}
    if [ -z "${SCREENPRESENTER_DEST:-}" ] && [ ! -w /Applications ]; then
        dest="$HOME/Applications"
    fi
    mkdir -p "$dest"
    dest=$(cd "$dest" && pwd)
    [ -w "$dest" ] || fail "无法写入目标目录：$dest"
    app="$dest/ScreenPresenter.app"

    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT

    echo "正在下载 ScreenPresenter…"
    base=https://github.com/HapticTide/ScreenPresenter/releases/latest/download
    curl -fsSL "$base/SHA256SUMS.txt" -o "$tmp/SHA256SUMS.txt"
    if grep -E '^[0-9a-fA-F]{64}  ScreenPresenter\.zip$' "$tmp/SHA256SUMS.txt" > "$tmp/ScreenPresenter.sha256"; then
        zip_name="ScreenPresenter.zip"
    else
        # 兼容仅包含版本化压缩包的历史 Release（如 ScreenPresenter-1.2.6.zip）。
        sed -nE '/^[0-9a-fA-F]{64}  ScreenPresenter-[0-9A-Za-z._-]+\.zip$/{p;q;}' "$tmp/SHA256SUMS.txt" > "$tmp/ScreenPresenter.sha256"
        [ -s "$tmp/ScreenPresenter.sha256" ] || fail "校验文件中未找到 ScreenPresenter 安装包记录。"
        zip_name=$(awk '{print $2}' "$tmp/ScreenPresenter.sha256")
    fi

    curl -fsSL "$base/$zip_name" -o "$tmp/$zip_name"
    (cd "$tmp" && shasum -a 256 -c ScreenPresenter.sha256 >/dev/null 2>&1) || fail "下载文件 SHA-256 校验未通过。"
    ditto -x -k "$tmp/$zip_name" "$tmp/new"
    [ -d "$tmp/new/ScreenPresenter.app" ] || fail "压缩包中未包含 ScreenPresenter.app。"

    # 仅退出即将被替换的这一份应用及其内嵌音频辅助进程。
    escaped_app=$(printf '%s' "$app" | sed 's/[][\.^$*+?(){}|]/\\&/g')
    running_main="^${escaped_app}/Contents/MacOS/ScreenPresenter\$"
    running_helper="^${escaped_app}/Contents/Helpers/ScreenPresenterAudioHelper\\.app/Contents/MacOS/ScreenPresenterAudioHelper\$"
    if pgrep -f "$running_main" >/dev/null || pgrep -f "$running_helper" >/dev/null; then
        echo "正在退出运行中的 ScreenPresenter…"
        pkill -f "$running_main" || true
        i=0
        while pgrep -f "$running_main" >/dev/null && [ "$i" -lt 50 ]; do
            sleep 0.2
            i=$((i + 1))
        done
        pkill -f "$running_helper" || true
    fi

    # 原子替换：旧版本移入临时目录（退出时自动清理），若新版本移入失败则恢复旧版本。
    [ -e "$app" ] && mv "$app" "$tmp/old.app"
    if ! mv "$tmp/new/ScreenPresenter.app" "$app"; then
        [ -e "$tmp/old.app" ] && mv "$tmp/old.app" "$app"
        fail "无法将 ScreenPresenter.app 移入 $dest。"
    fi

    version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist" 2>/dev/null || true)
    echo "已安装 ScreenPresenter ${version:+$version }至 $dest"
    open "$app"
}

main "$@"
