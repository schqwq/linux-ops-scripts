#!/usr/bin/env bash
set -euo pipefail

# 1. 权限校验：必须 root / sudo 运行才能读 /var/log/secure
if [ "$(id -u)" -ne 0 ]; then
    echo "请使用 sudo 运行本脚本，例如: sudo $0 [all|ssh|nginx]"
    exit 1
fi

MODE="${1:-all}"
TOP_N="${TOP_N:-10}"
SECURE_LOG="/var/log/secure"
NGINX_LOG="/var/log/nginx/access.log"

audit_ssh() {
    echo "=== [1] SSH 认证失败 Top ${TOP_N} 来源 IP（已排除 sudo 自引用）==="
    if [ ! -f "$SECURE_LOG" ]; then
        echo "未找到日志文件: $SECURE_LOG"
        return
    fi
    # 精准锚定 sshd[PID]: 避免匹配到 sudo grep 审计记录
    local result
    result=$(grep -E "sshd\[[0-9]+\]: (Failed password|Invalid user)" "$SECURE_LOG" 2>/dev/null \
        | awk '{for(i=1;i<=NF;i++) if($i=="from") print $(i+1)}' | sort | uniq -c | sort -nr | head -n "$TOP_N" || true)
    if [ -z "$result" ]; then
        echo "暂无 SSH 暴力破解失败记录"
    else
        echo "$result"
    fi
}

audit_nginx() {
    echo "=== [2] Nginx 访问日志审计（Top ${TOP_N}）==="
    if [ ! -f "$NGINX_LOG" ]; then
        echo "未找到日志文件: $NGINX_LOG"
        return
    fi
    echo "--- 访客 IP 排行 ---"
    awk '{print $1}' "$NGINX_LOG" | sort | uniq -c | sort -nr | head -n "$TOP_N"
    echo "--- HTTP 状态码分布 ---"
    awk '{print $9}' "$NGINX_LOG" | sort | uniq -c | sort -nr
    echo "--- 高频探测路径 (URI) ---"
    awk '{print $7}' "$NGINX_LOG" | sort | uniq -c | sort -nr | head -n "$TOP_N"
}

echo "========================================"
echo "安全日志审计报告 | 模式: ${MODE} | 时间: $(date '+%F %T')"
echo "========================================"

case "$MODE" in
    ssh)
        audit_ssh
        ;;
    nginx)
        audit_nginx
        ;;
    all)
        audit_ssh
        echo ""
        audit_nginx
        ;;
    *)
        echo "不支持的参数: ${MODE}，用法: sudo $0 [all|ssh|nginx]"
        exit 1
        ;;
esac
